extends "res://factory.gd"

# Right-hand walls, in floor-plan coordinates. Each recess opens onto the walkable west side.
const CREVICE_SITES := [
	Vector2(489.4,418), Vector2(925,419), # Parts store and assembly room.
	Vector2(391.5,187), Vector2(1146.5,252), # West and east side passages.
]

func _ready()->void:
	$Equipment/WallCrevice.wall_aligned_bounds = true
	for point in $Floor.active_plan.get("crevices",CREVICE_SITES):
		var site := WallCrevice.new()
		site.position = MapFloor.world(point.x,point.y) + WallCrevice.INWARD * (FloorPlan.WALL * 0.5 + 0.1)
		site.wall_aligned_bounds = true
		$Equipment.add_child(site)
	super()
	$RoomSight.show_known_walls = true
	for prop in get_children():
		if prop is Fixture:
			prop.overhead=true
			prop.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
			if prop.searchable:
				prop.frame=prop.footprint
				if prop.passcode:continue
				prop.picture=SceneArt.texture("storage/"+prop.kind+".png")
				var leaf=prop.door
				if leaf is HingedDoor:
					leaf.visual_panel=SceneArt.texture("storage/vault-leaf.png") if prop.kind=="safe" else SceneArt.texture("storage/tall-leaf.png")
					leaf.visual_handle=SceneArt.texture("storage/wheel.png") if prop.kind=="safe" else SceneArt.texture("storage/bar.png")
				else:
					leaf.visual_panel=SceneArt.texture("storage/"+{"locker-low":"slider","crate":"shutter","toolbox":"drawer"}[prop.kind]+".png")
					leaf.visual_handle=SceneArt.texture("storage/bar.png")
				leaf.queue_redraw()
			else:
				prop.picture=SceneArt.texture(prop.kind+".png")
	preload("res://pixel_top/door_art.gd").apply($Doors)
	# Covers are drawn by the floor. Their inspection targets are flush and walkable.
	for site in $Floor.service_sites():
		var cover:=SceneFurnishing.new()
		cover.kind="service"
		cover.extent=$Floor.SERVICE_SIZE
		cover.picture=$Floor.service_art
		cover.position=MapFloor.world(site[0],site[1])
		cover.collision_layer=0
		cover.collision_mask=0
		cover.add_to_group(&"survey_fixtures")
		add_child(cover)
		scenery.append(cover)
	var placed := {}
	for entry in $Floor.active_plan.furnishings:
		var kind: String = entry[0]
		if kind == "cot": continue
		var extent: Array = $Floor.active_plan.furniture_sizes[kind]
		var size := Vector2(extent[0],extent[1]) * MapFloor.PLAN_SCALE
		var furnishing: SceneFurnishing
		if kind == "stool":
			var stool := Stool.new()
			stools.append(stool)
			furnishing = stool
		else:
			furnishing = SceneFurnishing.new()
			var box := RectangleShape2D.new()
			box.size = size
			var collision := CollisionShape2D.new()
			collision.shape = box
			furnishing.add_child(collision)
		furnishing.kind=kind
		furnishing.extent=size
		furnishing.add_to_group(&"survey_fixtures")
		furnishing.position = MapFloor.world(entry[1],entry[2])
		furnishing.name = kind
		furnishing.collision_layer = SceneFurnishing.height_range(kind)
		furnishing.collision_mask = 0
		var sprite := Sprite2D.new()
		sprite.texture = SceneArt.texture("furniture/"+kind+(".svg" if kind in ["mop-cart","monitor-console"] else ".png"))
		if furnishing is Stool: furnishing.sprite = sprite
		furnishing.picture=sprite.texture
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var fit := size / sprite.texture.get_size()
		sprite.scale = Vector2.ONE * minf(fit.x, fit.y)
		furnishing.add_child(sprite)
		add_child(furnishing,true)
		if kind in SceneFurnishing.Surface.FACES:
			# Repeated props share a model. Only the aisle-facing copy gets a working surface.
			var copy: int = placed.get(kind,0)
			placed[kind] = copy + 1
			if copy == (1 if kind == "parts-bins" else 0):
				furnishing.surface = SceneFurnishing.Surface.new()
				furnishing.surface.setup(furnishing,$Floor)
		if furnishing is Stool: move_child(furnishing, player.get_index())
		scenery.append(furnishing)

	if $Floor.lamps:
		$Floor.lamps.dress(self,$Floor.ground_effects)
		apply_lighting()

func apply_lighting() -> void:
	if not $Floor.lamps or DisplayServer.get_name() == "headless": return
	const Pipeline := preload("res://pixel_top/render/pipeline.gd")
	var pipeline := get_node_or_null("FoundryRender") as Pipeline
	if $Floor.Options.scene_quality == $Floor.Options.Quality.CLASSIC:
		# Restore the main canvas before the next draw, including while paused.
		if pipeline: pipeline.free()
	elif pipeline:
		pipeline.apply_quality()
	else:
		add_child(Pipeline.new())

func describe_fixture(subject:Variant, inspect_contents:=true)->Array:
	var info:=super(subject,inspect_contents)
	if info.is_empty():return info
	if subject is Node and subject.get_parent() is Fixture:subject=subject.get_parent()
	var kind:String
	if subject is Fixture:
		kind="electronic-safe" if subject.passcode else subject.kind
		if subject.searchable and subject.door.opened:kind+="-open"
	elif subject is SceneFurnishing:kind=subject.kind
	elif subject is Patrol:
		if subject.kind==Patrol.Kind.TURRET:return info
		if subject.iron:kind="patrol-iron"
		else:kind="patrol-drone" if subject.kind==Patrol.Kind.DRONE else "patrol-box"
	elif subject is Rect2:kind="wall"
	elif not subject is Node:return info
	elif subject is Actor.Bed:kind="cot"
	elif subject is AccessDoor.Reader:kind="card-reader"
	elif subject is AccessDoor:kind="alarm-gate" if alarm_gates.has(subject) else "access-panel"
	elif subject is HingedDoor:kind="hinged-panel"
	elif subject in door_names:kind="sliding-panel"
	elif subject is WallCrevice:kind="crevice"
	else:return info
	var pixel_info:=info.slice(0,4)
	if pixel_info.size()==3:pixel_info.append("")
	if subject is WallCrevice:
		pixel_info[2] = preload("res://pixel_top/crevice.svg")
	var extension := ".tscn" if kind in ["patrol-iron","alarm-gate","crevice","mop-cart","monitor-console","electronic-safe","electronic-safe-open"] else ".glb"
	pixel_info.append(SceneArt.model(kind+extension))
	if info.back() is Dictionary:pixel_info.append(info.back())
	return pixel_info
