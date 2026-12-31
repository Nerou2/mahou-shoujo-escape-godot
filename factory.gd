extends "res://factory/factory.gd"

const Terms := preload("res://factory/terms.gd")

const SceneArt := preload("res://pixel_top/scene_art.gd")
const Keys := preload("res://factory/key_bindings.gd")

const SceneFurnishing:=preload("res://pixel_top/furnishing.gd")
const Stool := preload("res://pixel_top/stool.gd")
var stools: Array[Stool] = []
@onready var deployments := preload("res://factory/deployments.gd").new(self)
@onready var magnet_plates := preload("res://factory/magnet_hook.gd").new()
const FloorTraps := preload("res://factory/floor_traps.gd")
const FloorAccess := preload("res://factory/floor_access.gd")
var traps: FloorTraps
@onready var exit_circle := preload("res://factory/exit_circle.gd").new()
const AlarmGate := preload("res://factory/alarm_gate.gd")
var alarm_gates: Dictionary[AccessDoor,AlarmGate] = {}
const ThinHook := preload("res://pixel_top/thin_hook.gd")
const Rooms := preload("res://factory/rooms.gd")
const MapFloor:=preload("res://search_floor.gd")
const Fixture:=preload("res://search_fixture.gd")
const CabinetTrack:=preload("res://cabinet_track.gd")
# Fixture artwork and catches were authored at 40 units per metre.
# The player silhouette spans 55 cm across the shoulders.
const FIXTURE_SCALE:=Actor.RIM_RADIUS*2.0/(.55*40.0)
const TableLayout:=preload("res://factory/table_layout.gd")
const Loot:=preload("res://factory_loot.gd")
const Remote:=preload("res://items/remote.gd")
@onready var supplies:=FieldSupplies.new()
const MapPanel:=preload("res://map_view.gd")
const InterfaceOptions:=preload("res://factory/display_options.gd")
const Progress:=preload("res://player/escape_progress.gd")
const RunState := preload("res://factory/run_state.gd")
const OldSaves := preload("res://factory/old_saves.gd")
var run_seed: int
var vault_seed: int
var scene_seed: int
var _fixed_opening := false
var initial_alert := 0:
	get: return 100 if _fixed_opening else initial_alert
var custody_count := 0
var hardcore := false
const AUTOSAVE_INTERVAL := 600.0
var _next_autosave := AUTOSAVE_INTERVAL
var drop_rng := RandomNumberGenerator.new()
const Vaults := preload("res://factory/vaults.gd")
# Read through the stage under this name, here and in the online branch.
var layout_revision := MapFloor.LAYOUT_REVISION
var needle_home:Vector2
var _pickup_scan := 0.0
# Unused here. The online branch still sets it.
var resume_data := {}
@export var debug_factory:=false:
	set(value): debug_factory = value and preload("res://factory/build_mode.gd").allows_tools()
var card_rooms:Dictionary={}
var new_doors:Dictionary={}
var _door_by_room:Dictionary[String,Openable]={}
var containers:Array[Fixture]=[]
const INSPECTION_REACH := 1.5 * Patrol.UNITS_PER_METRE
var _initial_stock:Dictionary[Fixture,Array]={}
var archive_papers:Array[Actor.Item]=[]
var vent_ready:Dictionary[int,float]={}
var _pending_closures:Array[Openable]=[]
var _tool_duct: Array[WallVent] = []
var _duct_motion := Vector2.ZERO
var _duct_arrival: WallVent
var _blocked_duct: WallVent
var _nearby_target:Node2D
var scenery:Array[Node2D]=[]
const SEARCH_RANGE:=72.0
const CONTAINER_RANGE:=22.0

class Nearby:
	var openables:Array[Openable]=[]
	var containers:Array[Fixture]=[]
	var scenery:Array[Node2D]=[]
	var corners:Array[Node2D]=[]
	var screws:Array[SceneFurnishing]=[]
	var surfaces:Array[SceneFurnishing]=[]
	var water:Array[SceneFurnishing]=[]
	var ducts:Array[WallVent]=[]
	var walls:Array[Rect2]=[]
	var readers:Array[AccessDoor.Reader]=[]

var _nearby_cells:Dictionary[Vector2i,Nearby]={}
var _empty_cell:=Nearby.new()
var _chosen_loot:Actor.Item
@onready var contents_panel:=preload("res://container_contents.gd").new()
var quick_open:=preload("res://factory/quick_open.gd").new()
var _box_options:=-1
var _box_pocket_available:=false
var readers:Array[AccessDoor]=[]
var total:=0
var escaped:=false
const Miracle := preload("res://factory/miracle.gd")
var miracle: Miracle
@onready var mission:=preload("res://factory/mission_strip.gd").new()
@onready var report:=preload("res://factory/escape_report.gd").new()
var landmarks := MapPanel.Landmarks.new()
@onready var annotations := MapPanel.Landmarks.Notes.new()
@onready var overview:=MapPanel.new()
@onready var minimap:=preload("res://factory/minimap.gd").new()
@onready var counter:=preload("res://factory/shift_strip.gd").new()
var _shown_inspection:=0
@onready var ui:=CanvasLayer.new()

func apply_interface()->void:
	get_window().content_scale_factor=InterfaceOptions.ui_percent/100.0
	if is_node_ready():minimap.restore_layout()

func _enter_tree()->void:
	var window:=get_window()
	var original_scale:=window.content_scale_factor
	tree_exiting.connect(func():window.content_scale_factor=original_scale,CONNECT_ONE_SHOT)
	apply_interface()
	RunState.prepare(self)
	_next_autosave = (floorf(run_seconds / AUTOSAVE_INTERVAL) + 1.0) * AUTOSAVE_INTERVAL
	# Paused menus can switch scenes without another physics tick.
	tree_exiting.connect($Player.build.progress.check_balance,CONNECT_ONE_SHOT)
	# Populate the original Doors collection before sight and interaction register it.
	for path in ["GroundItems/StoragePass","GroundItems/CellDoorKey","GroundItems/StorageSaw","GroundItems/StorageOil","GroundItems/CellWire"]:
		get_node(path).free()
	var floor_plan:MapFloor=get_node("Floor")
	floor_plan.generate(run_seed)
	for furnishing in floor_plan.active_plan.furnishings:
		if furnishing[0]=="sewing-bench":
			# Keep the pickup ray outside the bench collider and away from the stool below.
			var half_width:float=floor_plan.active_plan.furniture_sizes["sewing-bench"][0]*MapFloor.PLAN_SCALE*0.5
			var bench := MapFloor.world(furnishing[1],furnishing[2])
			needle_home=bench+Vector2.RIGHT*(half_width+1.0)
			if layout_revision == OldSaves.FIRST_LAYOUT and not resume_data.has("scene_seed"):
				OldSaves.move_bench_needle(resume_data.items,bench+Vector2(8,4)*MapFloor.PLAN_SCALE,needle_home)
		if furnishing[0]=="cot":
			var cot:Actor.Bed=$Equipment/CellOneBed
			cot.position=MapFloor.world(furnishing[1],furnishing[2])
			var dims:Array=floor_plan.active_plan.furniture_sizes.cot
			cot.footprint=Vector2(dims[0],dims[1])*MapFloor.PLAN_SCALE
			cot.custom_art=SceneArt.texture("furniture/cot.png")
			cot.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	for path in ["Equipment/CellOneLocker","Equipment/StorageRack","Equipment/StorageCrate","GroundItems/StorageKey"]:
		get_node(path).free()
	for spring in $ManaSprings.get_children():spring.free()
	var crevice:Array=Rooms.info(Rooms.START).crevice
	$Equipment/WallCrevice.position=floor_plan.local_world(Rooms.START,crevice[0],crevice[1])-Vector2(6.6,0)
	for spec in floor_plan.active_plan.doors:
		var door:Openable
		var info:=Rooms.info(spec[3])
		if info.has("scene_door"):
			door=get_node("Doors/"+info.scene_door)
			if spec[3]==Rooms.START:
				door.handle_side=1
				door.body_push_enabled=true
		elif spec[3]==Rooms.GATE:
			door=$Doors/Exit
			readers.append(door)
		elif spec[4]=="转门":
			door=HingedDoor.new()
			door.round_knob=true
		elif spec[4]=="刷卡门":
			door=AccessDoor.new()
			# The exit uses its own scene door and always requires its card.
			door.free_passage=debug_factory
			door.has_handle=false
			door.body_push_enabled=false
			readers.append(door)
			for side in [1,-1]:
				var reader:=AccessDoor.Reader.new()
				reader.name="HallReader" if side==1 else "LandingReader"
				reader.position=Vector2(-28,8*side)
				reader.rotation=0 if side==1 else PI
				door.add_child(reader)
		else:door=preload("res://factory/door.gd").new()
		if door is AccessDoor:
			door.access_code=StringName("access_"+str(spec[3]))
			card_rooms[spec[3]]=door.access_code
			door.set_meta(&"card_label",str(spec[3])+"钥匙卡")
		else:
			door.starts_locked=not debug_factory
			door.lock_kind=Loot.room_lock_id(spec[3])
		door.position=MapFloor.world(spec[0],spec[1])
		door.rotation=PI/2 if spec[2] else 0.0
		if spec[3]==Rooms.GATE:
			door.rotation=Vector2.UP.angle_to(floor_plan.active_plan.exit_direction)
		# Swing into the store rather than the narrow return in the south passage.
		if door is HingedDoor and info.has("door_flip") and not spec[2]:door.rotation+=PI
		door.double_sided_handle=true
		door.collision_layer=7
		door.set_meta(&"room",Rooms.behind(spec[3]))
		_door_by_room[spec[3]]=door
		new_doors[door]=spec[3]+" · "+spec[4]
		if not door.get_parent():get_node("Doors").add_child(door)
	$PatrolEncounter.set_doors(new_doors)

func _ready()->void:
	add_child(supplies)
	for gate in readers:
		if gate != exit_gate:
			gate.room_side = $Floor.room_side(gate)
	for patch:Dictionary in $Floor.patches:
		if patch.name==Rooms.START:
			cell_bounds=patch.area
			break
	if debug_factory:
		if resume_data.is_empty():
			# Only the mouth reaches the high reader from the floor while standing.
			var slot := Actor.Inventory.Slot.MOUTH
			var card := Catalog.access_card(Rooms.GATE,exit_gate.access_code)
			player.inventory.receive(card,slot,player.held_height(slot),Actor.Item.Height.HIGH)
		# Wait for the patrols to attach their child visuals before freeing them.
		for unit in $Patrols.get_children():unit.free()
	perception.fixture_discovered.connect(landmarks.discover)
	if player.build.skill(&"plumber") >= 3:
		perception.fixture_discovered.connect(_preview_duct)
	super()
	player.crouch_pickup_ready.connect(_finish_crouch_pickup)
	player.actions_interrupted.connect(quick_open.cancel)
	door_names.merge(new_doors,true)
	# Replay world generation independently of title-screen and HUD randomness.
	seed(run_seed)
	drop_rng.seed = run_seed ^ 0x44524F50
	var plan:Dictionary=$Floor.active_plan
	var layouts:=TableLayout.roll(plan,run_seed,FIXTURE_SCALE)
	for room:String in layouts:
		var layout:Array=layouts[room]
		var safe_number:=0
		if room in Vaults.ROOMS:
			var site: Vector3 = Vaults.SITES[Vaults.ROOMS.find(room)]
			var at: Vector2 = Vector2(site.x,site.y) + plan.shifts[room]
			layout = layout + [["safe",at.x,at.y,site.z,false,true]]
		for spot:Array in layout:
			var prop:=Fixture.new()
			prop.room=room
			if spot.size()>5 and spot[5]:
				prop.passcode=Vaults.code(vault_seed,room)
			elif spot[0]=="safe":
				safe_number+=1
				prop.safe_number=safe_number
			prop.tier=3 if prop.passcode or (card_rooms.has(room) and spot==layout.front()) else (2 if spot[0]=="safe" else 1)
			var table_size:=TableLayout.SIZE*MapFloor.PLAN_SCALE/FIXTURE_SCALE if spot.size()>4 and spot[4] else Vector2.ZERO
			prop.prepare(spot[0],true,Vector2.ONE,table_size)
			prop.scale=Vector2.ONE*FIXTURE_SCALE
			prop.position=MapFloor.world(spot[1],spot[2])
			if prop.table:prop.position-=prop.table.position*prop.scale
			prop.rotation=spot[3]*PI*.5
			add_child(prop)
			prop.install_door()
			openables.append(prop.door)
			containers.append(prop)
			prop.door.open_changed.connect(perception.contents_changed)
			prop.door.open_changed.connect(_container_changed.bind(prop.door))
			prop.door.open_changed.connect(_report_open.bind(prop.door))
			if prop.kind=="safe" and not debug_factory:
				prop.door.open_changed.connect($PatrolEncounter.safe_opened.bind(prop))
			prop.door.lock_changed.connect(perception.survey_changed.emit)
	# A save lists its own stock. Saves from 0.03 and 0.04 lack the scene seed and replay the rolls.
	var stocked:=resume_data.has("scene_seed")
	if not stocked:
		var rules = Catalog if resume_data.is_empty() else OldSaves.new(layout_revision)
		Loot.populate(containers,card_rooms,debug_factory,player.build.skill(&"luck")>=3,initial_alert,hardcore,run_seed,rules)
	for box in containers:
		for item in box.loot:item.apply_pick_limit(player.build.points.y)
		_initial_stock[box]=box.loot.duplicate()
		Fixture.order_by_grade(box.loot)
	# Scenery has its own seed, so stock odds never move it.
	if stocked: scene_seed=resume_data.scene_seed
	elif resume_data.is_empty(): scene_seed=hash([run_seed,"scene"])
	else: scene_seed=OldSaves.continued_seed(run_seed)
	seed(scene_seed)
	for i in plan.cover.size():
		var f:Array=plan.cover[i]
		var kind:String=["cart","divider","rack"][i%3]
		var prop:=Fixture.new()
		var fit:Vector2=Vector2(minf(1,maxf(f[2],f[3])*MapFloor.PLAN_SCALE/(40*FIXTURE_SCALE*Fixture.SOLIDS[kind].x)),minf(1,minf(f[2],f[3])*MapFloor.PLAN_SCALE/(40*FIXTURE_SCALE*Fixture.SOLIDS[kind].y)))
		prop.prepare(kind,false,fit)
		prop.scale=Vector2.ONE*FIXTURE_SCALE
		prop.position=MapFloor.world(f[0]+f[2]/2,f[1]+f[3]/2)
		if f[2]<f[3]:prop.rotation=PI/2
		add_child(prop)
		scenery.append(prop)
	player.motion_requested.connect(func(motion: Vector2): _duct_motion = motion)
	var spawn:Array=Rooms.info(Rooms.START).spawn
	player.position=$Floor.local_world(Rooms.START,spawn[0],spawn[1])
	var access := _scatter_environment(plan)
	deployments.fixed_hooks = player.hook_sources.size()
	# The derived stage adds its furniture after this method returns.
	ready.connect(_index_nearby, CONNECT_ONE_SHOT)
	player.sync_skill_room()
	player.stamina=player.stamina_limit
	if resume_data.is_empty():
		if Terms.rank("weak_start"): player.stamina=player.stamina_limit*Terms.factor("weak_start")
		if Terms.rank("empty_mana"): player.mana=0.0
	camera.offset=Vector2.ZERO
	camera.reset_smoothing()
	camera.force_update_scroll()
	_camera_follow_started=true
	make_ui()
	traps = FloorTraps.new()
	traps.rng.seed = run_seed ^ 0x54524150
	$Floor.add_child(traps)
	traps.configure(player,$PatrolEncounter,access)
	for door in readers:
		if door.get_meta(&"room") in Vaults.ROOMS:
			var scanner := AlarmGate.new()
			scanner.install(self,door)
			alarm_gates[door] = scanner
	if preload("res://factory/display_options.gd").foundry:
		CaptureArm.install(self,access)
		add_child(lines)
		lines.install(self,access)
		traps.line_exclusion = lines.overlaps
	exit_circle.install(self,access)
	$PatrolEncounter.install_iron_dock()
	player.teleport_randomly = _teleport_randomly
	player.blink_allowed = _can_blink
	player.blink_to = _blink_to
	var hud:Control=$Overlay/Location
	$Overlay/Location/InventoryBar.remote_button.pressed.connect(_use_remote)
	contents_panel.drag_item = $Overlay/Location/InventoryBar.drag_container_item
	contents_panel.take_requested.connect(_take_listed_item)
	contents_panel.cycle_requested.connect(cycle_pickup)
	contents_panel.inspect_requested.connect(_inspect_listed_item)
	contents_panel.gui_input.connect(_contents_input)
	hud.prompt_resolved.connect(_sync_box_prompt)
	player.inventory.changed.connect(func():_box_options=-1)
	hud.add_child(contents_panel)
	hud.move_child(contents_panel,0)
	hud.event_log.attach(hud.console.map_header,contents_panel,hud.console.tab)
	hud.add_child(minimap)
	hud.move_child(minimap,0)
	minimap.configure($Floor,$RoomSight.memory,debug_factory,true,$InputDevice,landmarks)
	hud.add_child(mission)
	hud.move_child(mission,0)
	mission.bind(player.inventory,exit_gate,minimap,Loot.exit_safe(containers))
	miracle = Miracle.new()
	miracle.install(self)
	exit_gate.card_accepted.connect(hud.gate_accepted)
	if Terms.rank("gate_verify"):
		exit_gate.verification_time = _gate_check_time
		_register_archive_papers()
	player.inventory.received.connect(hud.mission_pickup.bind(card_rooms.get(Rooms.MONITOR,&"")))
	if not resume_data.is_empty():
		ready.connect(RunState.restore.bind(self),CONNECT_ONE_SHOT)
	if resume_data.is_empty() or not resume_data.items.records.any(func(row):return row.size()>10 and row[10].get("needle",false)):
		_place_needle()
	if resume_data.is_empty() and player.build.skill(&"reserve")>0:
		var starting_supplies:=Loot.prepared_supplies(player.build.skill(&"reserve"),run_seed)
		for item in starting_supplies:item.apply_pick_limit(player.build.points.y)
		_scatter_items(starting_supplies,player.global_position)
	if get_tree().has_meta(Progress.Pool.PENDING):
		var keys:Array=get_tree().get_meta(Progress.Pool.PENDING)
		get_tree().remove_meta(Progress.Pool.PENDING)
		if not debug_factory and resume_data.is_empty() and not _load_supplies(keys):
			hud.event_log.record("背包未装入，物品仍在仓库。",&"blocked")
	annotations.install(self)
	minimap.expand_requested.connect(open_map)
	_update_minimap(hud)

func _register_archive_papers()->void:
	archive_papers.clear()
	if not Terms.rank("gate_verify"):return
	# Track instances, not titles. Restocking can move papers between rooms.
	for box in containers:
		if box.room!=Rooms.ARCHIVE:continue
		for item in box.loot:
			if item.document_id:archive_papers.append(item)

func _gate_check_time()->float:
	var bag:=player.inventory
	for slot in [Actor.Inventory.Slot.MOUTH,Actor.Inventory.Slot.LEFT_HAND,Actor.Inventory.Slot.RIGHT_HAND,Actor.Inventory.Slot.FEET,Actor.Inventory.THIGH_START,Actor.Inventory.THIGH_START+1]:
		var item:=bag.drag_item(slot)
		if not item or not item.document_id:continue
		for member in item.stack_items():
			if member in archive_papers:return 2.0
	return 8.0

func _load_supplies(keys:Array)->bool:
	var bag:=player.inventory
	if keys.size()>bag.pockets.size():return false
	var items:=keys.map(Loot.stocked.bind(player.build.points.y))
	if items.has(null) or bag.pockets.any(func(item):return item!=null):return false
	# Move the seeded cards only after payment. Their original save IDs stay intact.
	var sources:={}
	for i in items.size():
		var code:StringName=items[i].key_for
		if code not in Progress.Pool.CARDS:continue
		for box in containers:
			var slot:=box.loot.find_custom(func(item):return item.key_for==code)
			if slot<0:continue
			items[i]=box.loot[slot]
			sources[items[i]]=box
			break
		if not sources.has(items[i]):return false
	if not player.build.progress.withdraw(keys,player.magic_proficiency):return false
	for card in sources:sources[card].loot.erase(card)
	for i in items.size():bag.pockets[i]=items[i]
	bag.changed.emit()
	return true

func _can_blink(at: Vector2) -> bool:
	if not at.is_finite() or at.distance_to(player.global_position) > spell_reach(player.Talents.BLINK) or at.is_equal_approx(player.global_position): return false
	var room: String = $Floor.location_at(at)
	if room.is_empty() or room == exit_gate.get_meta(&"room"): return false
	var heading := player.marker.global_rotation
	return bed.stays_on_side(at, heading, player.posture, false) and player.marker.fit_center(player.posture, at, heading, false) != Vector2.INF

func _blink_to(at: Vector2) -> bool:
	if not _can_blink(at): return false
	spell_fx.flash(Actor.Spell.Effect.BLINK, player.global_position)
	_relocate_player(at)
	return true

func _relocate_player(at: Vector2) -> void:
	if is_instance_valid(player.tow_source): player.tow_source.special.finish_hook(player.tow_source)
	player._interrupt_movement()
	if player.capture_arm:player.capture_arm.release()
	if player.zipper_hook: player.zipper_hook.release()
	bed.on_surface = false
	player.apply_fitted_posture(player.posture, at)
	player.sync_skill_room()
	_duct_motion = Vector2.ZERO
	_duct_arrival = null
	_blocked_duct = null
	_nearby_target=null
	perception.close_detail()
	camera.reset_smoothing()
	camera.force_update_scroll()

func _teleport_randomly() -> bool:
	# The floor grid excludes fixed furniture, thresholds and the exit landing.
	# Draw without replacement, leaving the map and its trap RNG untouched.
	var candidates := traps.sites.duplicate()
	var heading := player.marker.global_rotation
	while not candidates.is_empty():
		var i := player.spell_rng.randi_range(0, candidates.size() - 1)
		var at: Vector2 = candidates[i]
		candidates[i] = candidates.back()
		candidates.pop_back()
		if at.distance_to(player.global_position) < FloorTraps.GRID: continue
		var cell := Vector2i((at / FloorTraps.GRID).round())
		if traps.plates.has(cell) and not traps.spent.has(cell): continue
		if not bed.stays_on_side(at, heading, player.posture, false): continue
		if player.marker.fit_center(player.posture, at, heading, false) == Vector2.INF: continue
		_relocate_player(at)
		return true
	return false

func _mount_duct(start: Vector2, end: Vector2) -> Array[WallVent]:
	var pair: Array[WallVent] = []
	for point: Vector2 in [start, end]:
		var vent := WallVent.new()
		vent.mount(point, $Floor.walls)
		add_child(vent)
		vent.room = $Floor.location_at(vent.global_position + vent.normal * 5.0)
		ducts.append(vent)
		pair.append(vent)
	pair[0].other = pair[1]
	pair[1].other = pair[0]
	if player.build.skill(&"plumber") >= 3:
		for vent in pair:
			vent.exit_room = vent.other.room
	return pair

func needle_height_at(point:Vector2)->int:
	return Actor.Item.Height.MEDIUM if point.is_equal_approx(needle_home) else player.support_height_at(point)

func _place_needle()->void:
	var ground:=GroundPickup.new()
	$GroundItems.add_child(ground)
	ground.global_position=needle_home
	ground.stock(Catalog.make(&"needle"),needle_height_at)
	_register_ground(ground)

func _drop_iron(unit:Patrol)->void:
	if unit.bonus_claimed:return
	unit.bonus_claimed=true
	unit.cargo.append(Catalog.make(&"master_key"))
	unit.cargo.append(Catalog.recording(Progress.Skills.RARE[drop_rng.randi_range(0,Progress.Skills.RARE.size()-1)],3))
	var vault=mission.vault
	if vault:
		for item in vault.loot:
			if item.key_for==exit_gate.access_code:
				vault.loot.erase(item)
				unit.cargo.append(item)
				vault.searched=vault.loot.is_empty()
				vault.restocked.emit()
				perception.restocked(vault)
				mission._update_goal()
				break
	_drop_cargo(unit)
	var profile:=player.build.progress
	var previous:=profile.skill_level(&"miracle")
	var before_coins:int = profile.archive.coins
	var rank:=profile.defeat_iron()
	if rank<0:
		player.action_reported.emit("铁男奖励保存失败",&"enemy")
	elif rank==0:
		# A replay restores the local effect without granting the account reward again.
		if player.miracle_time<=0 and player.build.skill(&"miracle")>0:
			miracle.transform_now(false)
	else:
		var reward:=tr("稀有碎片 +1")
		if rank<=3:
			var value:=tr("%d 级") % rank if rank>previous else tr(Progress.Skills.progress(profile.tapes[&"miracle"],&"miracle"))
			reward=tr(Progress.Skills.NAMES[&"miracle"])+"  "+value
		player.action_reported.emit(reward+tr("  ·  魔法币 +%d") % (profile.archive.coins-before_coins),&"info")
		if previous==0:miracle.transform_now(true)
		else:miracle.refresh()

func _drop_enemy_loot(unit:Patrol)->void:
	if unit.iron:
		_drop_iron(unit)
		return
	if unit.kind != Patrol.Kind.TURRET:miracle.gain(20 if unit.elite else 10)
	if not unit.bonus_claimed:
		unit.cargo.append(Loot.enemy_key(drop_rng))
		unit.bonus_claimed=true
	if unit.kind in [Patrol.Kind.DRONE,Patrol.Kind.BOX]:
		unit.cargo.append(Catalog.shard(Actor.Item.Rarity.RARE if unit.kind==Patrol.Kind.BOX else Actor.Item.Rarity.UNCOMMON))
	_drop_cargo(unit)

func _scatter_items(items:Array,origin:Vector2)->void:
	var landings:=PackedVector2Array()
	for item in items:
		var ground:=GroundPickup.new()
		$GroundItems.add_child(ground)
		landings.append(ground.scatter_from(player,item,origin,landings))
		_register_ground(ground)

func _drop_cargo(unit:Patrol)->void:
	if unit.cargo.is_empty():return
	var first:Actor.Item=unit.cargo[0]
	var names:=PackedStringArray()
	_scatter_items(unit.cargo,unit.global_position)
	for item in unit.cargo:
		names.append(item.inventory_label())
	unit.cargo.clear()
	unit.sensed_cargo=0
	var brief := tr("掉落 ") + names[0]
	if names.size()>1: brief += tr(" 等%d件") % names.size()
	player.report_action(tr("%s掉落了%s") % [tr(unit.title),tr("、").join(names)], &"machine", first, brief)

func _scan_drops(delta:float)->void:
	if $GroundItems.get_child_count()==0:return
	for unit:Patrol in $PatrolEncounter.units:
		if is_instance_valid(unit.pickup_target):unit.advance_pickup(delta)
	_pickup_scan-=delta
	if _pickup_scan>0:return
	_pickup_scan=0.2
	var available:Array[GroundPickup]=[]
	for ground:GroundPickup in $GroundItems.get_children():
		if not ground.settled or not ground.item or ground.is_queued_for_deletion():continue
		if ground.patrol_delay>0:
			ground.patrol_delay=maxf(0,ground.patrol_delay-_pickup_scan)
			continue
		if ground.item.is_needle and ground.global_position.is_equal_approx(needle_home):continue
		available.append(ground)
	if not available.is_empty():$PatrolEncounter.collect_in_passage(available)

func _seize(entire_map:bool,keep:Array[int]=[])->Array[Actor.Item]:
	# Map scope affects ground pickups only. Neither search can access magic pockets.
	var seized:=player.inventory.confiscate(false,keep)
	for pickup in pickups:
		if not pickup.item or pickup.is_queued_for_deletion():continue
		if pickup is WallCrevice and pickup!=$Equipment/WallCrevice:continue
		if entire_map and pickup is GroundPickup and pickup.item.is_room_key():continue
		if not entire_map:
			var at:=pickup.global_position
			if at.distance_to(player.global_position)>INSPECTION_REACH:continue
			if pickup is WallCrevice:at+=pickup.inward
			if not $RoomSight.clear_between(player.global_position,at):continue
		seized.append(pickup.item)
		if pickup is GroundPickup:pickup.set_physics_process(false)
		pickup.finish_remote_pickup()
	if not seized.is_empty():_seizure_changed()
	return seized

func _seizure_changed()->void:
	player.cancel_transfer()
	_cancel_hold()
	perception.contents_changed()

func confiscate_one(inspector:Patrol)->Actor.Item:
	if inspector.global_position.distance_to(player.global_position)>INSPECTION_REACH or not inspector.has_line_to(player.global_position):return null
	var item:=player.inventory.confiscate_one(player.body.thigh_storage_site()!=&"")
	if not item:
		for ground:GroundPickup in $GroundItems.get_children():
			if not ground.settled or not ground.item or ground.is_queued_for_deletion():continue
			if ground.global_position.distance_to(player.global_position)>INSPECTION_REACH or not inspector.can_collect(ground):continue
			if ground.item.is_needle and ground.global_position.is_equal_approx(needle_home):continue
			item=ground.item
			var kept:=item.detach_key(item)
			if kept:
				ground.item=kept
				ground.queue_redraw()
			else:
				ground.set_physics_process(false)
				ground.finish_remote_pickup()
			break
	if item:
		_seizure_changed()
		if not player.dispel_magic_knife(item):inspector.cargo.append(item)
	return item

func confiscate_items(inspector:Patrol)->int:
	var count:=0
	for item in _seize(false):
		count+=item.quantity
		if player.dispel_magic_knife(item):continue
		if inspector:inspector.cargo.append(item)
		else:_drop_item(item,true)
	return count

func _renew_vaults()->void:
	vault_seed = Vaults.next_seed(vault_seed)
	var cards := player.inventory.recall_vault_cards()
	for pickup in pickups:
		if not pickup.item or pickup.item.key_group()!=&"card":continue
		var kept=pickup.item.recall_pins(cards)
		if kept:
			pickup.item=kept
			pickup.queue_redraw()
			continue
		pickup.set_physics_process(false)
		pickup.finish_remote_pickup()
	for box in containers:
		if box.passcode:
			box.passcode = Vaults.code(vault_seed,box.room)
			box.door.passcode = box.passcode
		for i in range(box.loot.size()-1,-1,-1):
			var item = box.loot[i]
			var kept=item.recall_pins(cards)
			if kept:box.loot[i]=kept
			else:box.loot.remove_at(i)
	$PatrolEncounter.renew_vault_cards(cards)

func reset_after_custody()->void:
	custody_count += 1
	miracle.finish(true)
	var boss=$PatrolEncounter.iron_unit
	if boss and boss.health>0:
		boss.release()
		boss.panel=null
		boss.upgrade=0
		if boss != $PatrolEncounter._carrier: boss.disengage()
	for door in openables:
		if not door is HingedDoor:door.breached=false
	Terms.counters.clear()
	player.spell_cooldowns.erase("terms_fatigue")
	if player.capture_arm:player.capture_arm.release()
	var recovered := deployments.clear()
	for stool in stools:
		stool.relocate(stool.home)
	_renew_vaults()
	$PatrolEncounter.security.redeploy()
	_duct_arrival = null
	_blocked_duct = null
	_duct_motion = Vector2.ZERO
	for vent in ducts:
		vent.restore_grille()
	vent_ready.clear()
	exit_gate.reset_verification()
	if lines:lines.custody()
	if traps:traps.reset_layout()
	for scanner in alarm_gates.values(): scanner.reroll(vault_seed)
	_cancel_hold()
	var keep:=player.inventory.custody_protection(player.build.skill(&"pyramid"),drop_rng)
	var loose:Array[Actor.Item]=[]
	loose.append_array(recovered)
	for item in _seize(true,keep):
		if item.is_needle and item.reusable:
			_place_needle()
			continue
		if player.dispel_magic_knife(item):continue
		if item.is_room_key():_drop_item(item,true)
		else:loose.append(item)
	var retained:=player.inventory.pockets.duplicate()
	if player.inventory.garter:retained.append(player.inventory.garter)
	for slot in keep:retained.append(player.inventory.item_at(slot))
	for site in crevices:
		if site.item:retained.append(site.item)
	for unit:Patrol in $PatrolEncounter.units:
		retained.append_array(unit.cargo)
	Loot.redistribute(_initial_stock,loose,retained,drop_rng)
	_register_archive_papers()
	for box in containers:
		Fixture.order_by_grade(box.loot)
		box.searched=box.loot.is_empty()
		box.queue_redraw()
		box.restocked.emit()
		perception.restocked(box)
	_pending_closures.clear()
	for door in openables:
		door.release_grip()
		_pending_closures.append(door)
	_close_after_custody()
	perception.contents_changed()
	_refresh_counter()
	player.action_reported.emit("箱柜物品已重置",&"open")

func _close_after_custody()->void:
	# A moving unit can momentarily obstruct a leaf. Retry after it clears.
	for index in range(_pending_closures.size()-1,-1,-1):
		var door:=_pending_closures[index]
		# Keep the cell pending even if the escort is interrupted before leaving.
		if door==cell_gate and $PatrolEncounter._carrier:continue
		if new_doors.has(door) and $PatrolEncounter._occupied_doorway(door):continue
		if door is HingedDoor and door.breached:
			if $PatrolEncounter._player_crossing(door) or not door.repair_panel():continue
		var closed:=door.secure_after_escort(player) if door.starts_locked else door.close_for_enemy(player)
		if closed:_pending_closures.remove_at(index)

func _scatter_environment(plan:Dictionary)->FloorAccess:
	var solids:Array[Rect2]=[]
	for entry:Array in plan.furnishings:
		var dims:Array=plan.furniture_sizes[entry[0]]
		var size:=Vector2(dims[0],dims[1])*MapFloor.PLAN_SCALE
		solids.append(Rect2(MapFloor.world(entry[1],entry[2])-size*0.5,size))
	for group in [containers,scenery]:
		for prop in group:solids.append(prop.survey_bounds().abs())
	solids.append_array($Floor.walls)
	if preload("res://factory/display_options.gd").foundry:
		lines = LineTraps.new()
		lines.surfaces = solids.duplicate()
	var access := FloorAccess.new($Floor, solids, player.position, Actor.RIM_RADIUS)
	var blocked := access.blocked
	for vent in ducts:
		blocked.append(vent.survey_bounds().grow(Actor.Footprint.CONTACT_REACH))
	for site in crevices:
		blocked.append(site.approach_bounds())
	for door:Openable in $Doors.get_children():
		blocked.append(Rect2(door.position-Vector2(23,23),Vector2(46,46)))
	for site:Array in $Floor.service_sites():
		blocked.append(Rect2(MapFloor.world(site[0],site[1])-Vector2(14,8),Vector2(28,16)))
	var hook_sites := ThinHook.wall_sites($Floor, blocked)
	if layout_revision >= OldSaves.CREVICE_LAYOUT:
		_scatter_crevices(plan,access,hook_sites)
	_scatter_hooks(blocked,hook_sites)
	_scatter_ducts(plan,blocked)
	add_child(magnet_plates)
	magnet_plates.install(self,blocked)
	# Expand each obstacle once. Keep candidate order stable for seeded placement.
	for i in blocked.size():
		blocked[i]=blocked[i].grow(9)
	var by_room:Dictionary={}
	for patch:Dictionary in $Floor.patches:
		var room:String=patch.name
		if room==Rooms.EXIT:continue
		var area:Rect2=patch.area
		var interior:=area.grow(-9)
		if not interior.has_area():continue
		var nearby:Array[Rect2]=[]
		for obstacle in blocked:
			if obstacle.intersects(interior,true):nearby.append(obstacle)
		for x in [-1,1]:
			for y in [-1,1]:
				var inward:=Vector2(x,y)
				var corner:=area.get_center()-inward*area.size*0.5
				for inset in [Vector2(17,17),Vector2(27,17),Vector2(17,27),Vector2(27,27)]:
					var point:Vector2=corner+inward*inset
					if not interior.has_point(point):continue
					if nearby.any(func(obstacle:Rect2):return obstacle.has_point(point)):continue
					if not by_room.has(room):by_room[room]=[]
					by_room[room].append(point)
	var rooms:=by_room.keys()
	rooms.shuffle()
	var count:=randi_range(5,10)
	if player.build.skill(&"affinity") >= 2: count+=5
	# Fill distinct rooms first, then use unoccupied corners in compact layouts.
	var placed:=0
	for room:String in rooms + rooms:
		if placed>=count: break
		var choices:Array=by_room[room]
		if placed>=rooms.size():
			choices=choices.filter(_spring_spacing)
			if choices.is_empty(): continue
		var spring:=ManaSpring.new()
		spring.grade=randi_range(ManaSpring.Size.SMALL,ManaSpring.Size.LARGE)
		spring.position=choices.pick_random()
		spring.rolled_position=spring.position
		placed+=1
		$ManaSprings.add_child(spring)
		mana_springs.append(spring)
	# Repair after all rolls so one obstructed corner never rerolls later springs.
	for spring: ManaSpring in mana_springs:
		if not access.contains(spring.position):
			spring.position = _spring_landing(spring, access)
		blocked.append(Rect2(spring.position,Vector2.ZERO).grow(20))
	return access

func _spring_spacing(point: Vector2, moving: ManaSpring = null) -> bool:
	for other: ManaSpring in mana_springs:
		if other != moving and point.distance_squared_to(other.position) < 40.0 * 40.0: return false
	return true

func _spring_landing(spring: ManaSpring, access: FloorAccess) -> Vector2:
	var origin := spring.position
	var preferred: String = $Floor.location_at(origin)
	var best := Vector2.INF
	var nearest := INF
	for room in [preferred, MapFloor.RandomLayout.HALL]:
		for patch in $Floor.patches:
			if patch.name != room: continue
			var area: Rect2 = patch.area.grow(-9)
			if not area.has_area() or origin.distance_to(origin.clamp(area.position, area.end)) >= nearest: continue
			for point in access.free_points(area, FloorTraps.GRID * 0.25):
				var distance := point.distance_to(origin)
				if distance >= nearest or not _spring_spacing(point, spring): continue
				# Stay between plate rows or columns, even for traps stored in saves.
				var delta := (point - point.snapped(Vector2.ONE * FloorTraps.GRID)).abs()
				if maxf(delta.x,delta.y) <= FloorTraps.HALF: continue
				best = point
				nearest = distance
		if best.is_finite(): break
	return best

func _scatter_crevices(plan: Dictionary, access: FloorAccess, hook_sites: Dictionary) -> void:
	# Append after the original five so installed tools keep their saved indices.
	var fixed := Rooms.with("crevice_order").duplicate()
	fixed.sort_custom(func(a,b): return Rooms.info(a).crevice_order < Rooms.info(b).crevice_order)
	var hall := MapFloor.RandomLayout.HALL
	# Three rooms already hold one of the original five.
	var taken := Rooms.with("crevice") + Rooms.with("crevice_y")
	var rooms: Array = plan.wall_layouts.keys().filter(func(room): return room not in taken)
	var blocked := access.blocked.duplicate()
	for group in plan.turret_candidates:
		for p: Vector2 in group:
			blocked.append(Rect2(MapFloor.world(p.x,p.y),Vector2.ZERO).grow(16))
	# Keep the extra corridor sites away from the usable sides of low cart hooks.
	for prop in scenery:
		if prop is Fixture and prop.kind == "cart":
			blocked.append(prop.survey_bounds().abs().grow(2.0 * Actor.Footprint.CONTACT_REACH))
	var sites := ThinHook.wall_sites($Floor, blocked, rooms + [hall], 11.0)
	var reachable := func(spot): return access.contains(spot[0] + spot[1] * 14.0)
	# Compact rooms can have just one clear stretch. Reserve space for both fixtures.
	var apart := func(a,b): return a[0].distance_squared_to(b[0]) >= 18.0 * 18.0
	for room in sites:
		sites[room] = sites[room].filter(reachable)
		if not hook_sites.has(room): continue
		var hooks: Array = hook_sites[room].filter(reachable)
		sites[room] = sites[room].filter(func(spot): return hooks.any(apart.bind(spot)))
	var choices := rooms.filter(func(room): return room not in fixed and not sites[room].is_empty())
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed ^ 0x43524143
	for i in 2:
		fixed.append(choices.pop_at(rng.randi_range(0,choices.size()-1)))
	for room in fixed + [hall,hall,hall]:
		var options: Array = sites[room]
		if room == hall:
			options = options.filter(func(candidate):
				return not crevices.any(func(other): return other.position.distance_squared_to(candidate[0]) < 150.0 * 150.0)
			)
		if options.is_empty():
			push_error("No accessible wall for crevice in " + room)
			continue
		var spot: Array = options[rng.randi_range(0,options.size()-1)]
		if hook_sites.has(room):
			hook_sites[room] = hook_sites[room].filter(reachable).filter(apart.bind(spot))
		var site := WallCrevice.new()
		site.position = spot[0]
		site.rotation = WallCrevice.INWARD.angle_to(spot[1])
		site.wall_aligned_bounds = true
		$Equipment.add_child(site)
		_register_crevice(site)
		access.blocked.append(site.approach_bounds())

func _scatter_ducts(plan: Dictionary, blocked: Array[Rect2]) -> void:
	var rooms: Array = plan.wall_layouts.keys()
	rooms.erase(Rooms.MONITOR)
	rooms.erase(Rooms.ARCHIVE)
	var sites := ThinHook.wall_sites($Floor, blocked, rooms, WallVent.HALF_WIDTH+2.0)
	rooms = rooms.filter(func(room): return room != Rooms.START and not sites[room].is_empty())
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed ^ 0x56454e54
	var routes := _roll_duct_routes(rooms, sites, rng, 4 + mini(2, player.build.skill(&"plumber")))
	for i in routes.size():
		var endpoints: Array = routes[i]
		var pair := _mount_duct(endpoints[0],endpoints[1])
		if i==3: _tool_duct = pair
		var path := []
		for pt: Vector2 in endpoints:
			var p := (pt-MapFloor.OFFSET)/MapFloor.PLAN_SCALE
			path.append([p.x,p.y])
		plan.ducts.append(path)
		for vent in pair:
			blocked.append(vent.survey_bounds().grow(Actor.Footprint.CONTACT_REACH))

func _roll_duct_routes(rooms: Array, sites: Dictionary, rng: RandomNumberGenerator, count: int) -> Array:
	# Reserve the escape route first. Other links may reuse rooms, never the same opening.
	var links := []
	var routes := []
	for room in rooms: links.append([Rooms.START, room])
	for i in count:
		var link: Array = links.pop_at(rng.randi_range(0, links.size()-1))
		var endpoints := []
		for room in link:
			var options: Array = sites[room]
			var point: Vector2 = options[rng.randi_range(0, options.size()-1)][0]
			endpoints.append(point)
			sites[room] = options.filter(func(site): return point.distance_squared_to(site[0]) >= 44.0 * 44.0)
		routes.append(endpoints)
		if i == 0:
			for a in rooms.size():
				for b in range(a+1, rooms.size()):
					links.append([rooms[a],rooms[b]])
		links = links.filter(func(edge): return not sites[edge[0]].is_empty() and not sites[edge[1]].is_empty())
	# Saves and map pins expect the primary tool-room pair in this slot.
	var escape = routes.pop_front()
	routes.insert(3,escape)
	return routes

func _scatter_hooks(blocked: Array[Rect2], sites: Dictionary) -> void:
	for room: String in ThinHook.ROOMS:
		if sites[room].is_empty():
			push_error("No accessible wall for thin hook in " + room)
			continue
		var spot: Array = sites[room].pick_random()
		# Keep height rolls independent of the procedural layout RNG.
		var height := ThinHook.Height.MEDIUM if hash([run_seed, room, "hook"]) & 1 else ThinHook.Height.HIGH
		var hook := _mount_hook(spot[0], spot[1], height)
		blocked.append(hook.survey_bounds().expand(hook.position + hook.inward * Actor.Footprint.CONTACT_REACH))
	# Append cart hooks after wall hooks so saved wall indices remain stable.
	for prop in scenery.duplicate():
		if not prop is Fixture or prop.kind != "cart": continue
		var bounds: Rect2 = prop.survey_bounds().abs()
		var center := bounds.get_center()
		var normal := Vector2.DOWN if bounds.size.x >= bounds.size.y else Vector2.RIGHT
		for side: Vector2 in [normal, -normal, normal.orthogonal(), -normal.orthogonal()]:
			var mount := center + side * (absf(bounds.size.dot(side)) * 0.5 + 0.5)
			var access := Rect2(mount + side * 12.0, Vector2.ZERO).grow(10.5)
			if blocked.any(func(rect: Rect2): return rect.intersects(access, true)): continue
			_mount_hook(mount, side, ThinHook.Height.LOW)
			break

func _mount_hook(at: Vector2, normal: Vector2, height: int, magnetic := false) -> ThinHook:
	var hook := ThinHook.new()
	hook.position = at
	hook.mount_height = height
	hook.configure_quality(hash([run_seed, player.hook_sources.size(), "finish"]) % 100)
	if magnetic:
		hook.quality = ThinHook.MAGNETIC
		hook.remaining = ThinHook.CAPACITY[hook.quality]
		hook.set_meta(&"temporary_deployment",true)
	hook.inward = normal
	hook.rotation = Vector2.DOWN.angle_to(normal)
	add_child(hook)
	scenery.append(hook)
	player.hook_sources.append(hook)
	return hook

func make_ui()->void:
	ui.layer=4
	add_child(ui)
	$Overlay/Location.console.shift_home.add_child(counter)
	$PatrolEncounter.alert_changed.connect(_refresh_counter)
	$PatrolEncounter.visit_changed.connect(_refresh_counter)
	$PatrolEncounter.enemy_disabled.connect(_drop_enemy_loot)
	$PatrolEncounter.cargo_released.connect(_drop_cargo)
	$PatrolEncounter.start_shift(player.position,initial_alert,debug_factory,not resume_data.is_empty())
	if _fixed_opening: $PatrolEncounter.alert.start_at_maximum()
	_refresh_counter()
	minimap.security=$PatrolEncounter.security
	player.manual_unlock.connect(func():
		if Terms.use("alarm"):
			$PatrolEncounter.security.alarm(player.global_position)
			player.action_reported.emit("开锁触发了警报",&"enemy")
	)
	overview.security=$PatrolEncounter.security
	ui.add_child(overview)
	overview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overview.configure($Floor,$RoomSight.memory,debug_factory,false,$InputDevice,landmarks)
	overview.hide()
	overview.process_mode=Node.PROCESS_MODE_ALWAYS
	ui.add_child(report)
	report.map_requested.connect(func():
		report.hide()
		_show_overview())
	overview.dismissed.connect(func():
		overview.hide()
		if escaped:
			report.show()
			report.map.grab_focus()
		else:get_tree().paused=false)

func room_summary(room:String)->String:
	var gate := _door_by_room.get(room) as AccessDoor
	if gate and gate.free_passage:return "靠近时门会自动打开。"
	return Rooms.info(room).get("summary","")

func _container_status(box:Fixture)->Array:
	if box.searched:return [&"empty","已搜空"]
	if box.door.has_lock:
		if box.passcode:return [&"locked","4 位密码 · 手指或脚趾需自由"]
		return [&"locked","已上锁\n钥匙或撬具"]
	if box.door.opened:return [&"open","已打开" if contents_panel.source==box else "从正面搜索"]
	# Survey entries must stay valid when the player moves away.
	if _nearby_target==box and perception.selected<0:
		if box.door.is_gripped():return [&"held","已握住"]
		if box.to_local(player.position).y<box.footprint.end.y:return [&"around","绕到正面"]
		if player.global_position.distance_squared_to(box.door.interaction_point())>Openable.HAND_REACH**2:
			return [&"closer","再靠近些"]
		if box.door.reachable_grip_slot(player)<0:return [&"turn","调整姿势或朝向"]
	return [&"closed","未上锁"]

func describe_fixture(subject:Variant,inspect_contents:=true)->Array:
	if subject is ThinHook:return subject.detail()
	if subject is StringName:
		return [String(subject),room_summary(subject),-1]
	if subject is Node and subject.get_parent() is Fixture:subject=subject.get_parent()
	if subject is SceneFurnishing:
		var detail:Array=subject.detail()
		if subject.kind=="monitor-console" and $PatrolEncounter.security.command>=0:
			detail[1]="终端已锁定，收押后恢复"
		return detail
	if subject is Fixture:
		var model:String="res://models/"+subject.kind+".glb"
		if subject.searchable:
			var status:=_container_status(subject)
			var listed:bool=contents_panel.source==subject
			var detected:Dictionary=perception.NO_CONTENTS if listed else perception.sensed_contents(subject)
			var title:String=subject.title()
			var marks:={"title":title,"tier":subject.tier,"kind":"keypad" if subject.passcode else subject.kind,
				"height":subject.contact_height(),"height_label":"把手高度","state":status[0],"hint":status[1],"items":detected.items,"container":subject}
			if subject.table:
				marks.corner=subject.table.tabletop_height()
				marks.height_label="桌上箱"
			return [title+tr(" · %d级") % subject.tier,status[1]+detected.summary,subject.picture,"密码键盘" if subject.passcode else Fixture.DOORS[subject.kind],model,Fixture.HEIGHT[subject.kind],marks]
		var description:String={"cart":"推车上码着货箱，车沿有一枚低位挂钩。","divider":"金属隔板横在通道里。","rack":"货架上放着成箱的零件。"}[subject.kind]
		return [subject.title(),description,subject.picture,"",model,Fixture.HEIGHT[subject.kind],{"height":SceneFurnishing.height_range(subject.kind)}]
	var info:=super(subject,inspect_contents)
	var entrance = subject.get_parent() if subject is AccessDoor.Reader else subject
	if entrance is AccessDoor and alarm_gates.has(entrance):
		var requirements := alarm_gates[entrance].summary()
		if subject == entrance:
			info[0] = tr("%s · 安检门") % tr(entrance.get_meta(&"room"))
			info[1] = requirements
		else:
			info[1] = tr(info[1]) + "\n" + requirements
	if subject in door_names and not info.is_empty():
		var reader:=subject is AccessDoor
		var automatic:bool=reader and subject.automatic_at(player.global_position)
		var state:=&"open" if subject.opened else (&"card" if reader and not automatic else (&"locked" if subject.has_lock else &"closed"))
		info.append({"title":info[0],"tier":0,"kind":"reader" if reader else ("hinge" if subject is HingedDoor else "slide"),
			"height":0 if automatic or subject.breached else (Actor.Item.Height.HIGH if reader else Actor.Item.Height.MEDIUM),"height_label":"感应高度" if reader else "把手高度","state":state,"hint":info[1],"items":[]})
	if subject is Rect2 and info[2]==Detail.WALL and subject in cell_walls:
		return ["工具间墙壁",info[1],Detail.WALL]
	return info

# The large map supplies nearby contacts through the same interface as individual props.
func _register_contact_sources()->void:
	player.corner_sources.append(self)
	player.screw_sources.append(self)
	player.surface_source = self

func water_contact(part:StringName)->bool:
	for source in _nearby().water:
		if source.leverage(player,part)==SceneFurnishing.Surface.WATER:return true
	return false

func has_water_nearby()->bool:
	return not _nearby().water.is_empty()

func has_surface_nearby()->bool:
	return not _nearby().surfaces.is_empty()

# Both axes describe the same selected piece, never the room or the whole outfit.
func surface_bonus(part:StringName, item:Actor.Body.Binding)->Vector2i:
	var cell:=_nearby()
	if cell.surfaces.is_empty() or not item:return Vector2i.ZERO
	var result:=Vector2i.ZERO
	for prop in cell.surfaces:
		match prop.leverage(player,part):
			SceneFurnishing.Surface.EDGE: result.x=maxi(result.x,2)
			SceneFurnishing.Surface.ROUGH: result.x=maxi(result.x,3)
			SceneFurnishing.Surface.PAD:
				if not water_contact(part):result.y=maxi(result.y,2)
			SceneFurnishing.Surface.LIP:
				if item.trait_of("catch_edge"):result.y=3
	if result.x and (not item.trait_of("abrades") or not player.body.allows_active(item,item.Method.STRUGGLE)):result.x=0
	# The bonus changes the fit threshold itself. Other restrictions still apply.
	if result.y and (not item.trait_of("slip_track") or item.hook_assisted or item.action_dexterity(result.y)==0 or not player.body.allows_active(item,item.Method.SLIP,0,false)):
		result.y=0
	return result

func supports_part(actor:Actor,part:StringName)->bool:
	return supporting_corner(actor,part) != null

func supporting_corner(actor:Actor,part:StringName)->Node2D:
	for source in _nearby().corners:
		if source.supports_part(actor,part):return source
	return null

func screw_contacts(actor:Actor,part:StringName)->bool:
	for source in _nearby().screws:
		if source.screw_contacts(actor,part):return true
	return false

func _local_openables()->Array[Openable]:
	return _nearby().openables

func _nearby()->Nearby:
	return _nearby_cells.get(MapFloor.cell_at(player.position),_empty_cell)

func _cells_in(bounds:Rect2)->Array[Nearby]:
	var result:Array[Nearby]=[]
	for cell in MapFloor.cells_in(bounds):
		if not _nearby_cells.has(cell):
			_nearby_cells[cell]=Nearby.new()
		result.append(_nearby_cells[cell])
	return result

# Store candidates in map order for ties. Exact reach, sight and door state stay live.
func _index_nearby()->void:
	for stool in stools:
		stool.shifted.connect(_stool_shifted.bind(stool))
	# Cover the full swing and one contact radius each for the body and its motion.
	var contact:=maxf(INFO_RANGE,2.0*Openable.HAND_REACH)
	for fixture in openables:
		for cell in _cells_in(fixture.map_pointer_bounds().grow(contact)):
			cell.openables.append(fixture)
			if door_names.has(fixture):cell.corners.append(fixture)
	for prop in containers:
		var search:=Rect2(prop.position,Vector2.ZERO).grow(SEARCH_RANGE)
		if prop.table:player.marker.register_table(prop,prop.survey_bounds(),prop.door)
		var reach:=prop.survey_bounds().grow(CONTAINER_RANGE)
		for cell in _cells_in(search.merge(reach)):
			cell.containers.append(prop)
			if prop.table:cell.corners.append(prop.table)
	for prop in scenery:
		var bounds:Rect2=prop.survey_bounds()
		for cell in _cells_in(bounds.grow(INFO_RANGE)):
			cell.scenery.append(prop)
		if not prop is SceneFurnishing:continue
		if prop.kind in SceneFurnishing.OPEN_TABLES:player.marker.register_table(prop,bounds)
		for cell in _cells_in(bounds.grow(Actor.Footprint.CONTACT_REACH)):
			if prop.kind in SceneFurnishing.TABLES:cell.corners.append(prop)
			elif prop.kind=="service":cell.screws.append(prop)
		if prop.has_leverage():
			for cell in _cells_in(prop.leverage_bounds().grow(Actor.Footprint.CONTACT_REACH)):
				if prop.leverage_kind()==SceneFurnishing.Surface.WATER:cell.water.append(prop)
				else:cell.surfaces.append(prop)
	player.marker.enable_tables(Actor.Posture.SUPINE,player.posture)
	$RoomSight.index_cover(containers, scenery, $Equipment/CellOneBed, player.marker.table_bounds)
	for vent in ducts:
		for cell in _cells_in(Rect2(vent.position,Vector2.ZERO).grow(INFO_RANGE)):
			cell.ducts.append(vent)
	for wall:Rect2 in $Floor.walls:
		for cell in _cells_in(wall.grow(INFO_RANGE)):
			cell.walls.append(wall)
	for gate in readers:
		for reader:AccessDoor.Reader in [gate.front,gate.back]:
			var reach:=reader.global_transform*Rect2(Vector2.ZERO,Vector2.ZERO).grow(Actor.Footprint.CONTACT_REACH)
			for cell in _cells_in(reach):
				cell.readers.append(reader)

func _push_doors(motion: Vector2) -> void:
	super(motion)
	if motion.is_zero_approx(): return
	var hit: KinematicCollision2D
	for prop in _nearby().scenery:
		if not prop is Stool or prop == player.seat: continue
		if not hit:
			hit = player.move_and_collide(motion, true)
			if not hit: return
			if hit.get_collider() is Stool:
				if motion.dot(hit.get_normal()) < 0.0:
					hit.get_collider().push(hit.get_remainder())
				return
			if hit.get_collider() != $Floor and not door_names.has(hit.get_collider()): return
		# A wedged seat is narrower than the player. Allow the last nudge past the jamb.
		var offset: Vector2 = prop.global_position - player.global_position
		if offset.length() <= player.RIM_RADIUS + prop.radius + 3.0 and offset.normalized().dot(motion.normalized()) > 0.95:
			prop.push(motion)
			return

func _stool_shifted(previous: Rect2, stool: Stool) -> void:
	if stool == player.seat: player.sync_seat()
	var bounds := stool.survey_bounds()
	var before := MapFloor.cells_in(previous.grow(INFO_RANGE))
	var after := MapFloor.cells_in(bounds.grow(INFO_RANGE))
	for cell in before:
		if cell not in after:
			_nearby_cells[cell].scenery.erase(stool)
	if before != after:
		for cell in _cells_in(bounds.grow(INFO_RANGE)):
			if stool not in cell.scenery: cell.scenery.append(stool)
	perception.fixture_moved(stool, bounds)
	if previous.intersects(bounds):
		$PatrolEncounter._panel_moved(previous.merge(bounds), stool.collision_layer)
	else:
		$PatrolEncounter._panel_moved(previous, stool.collision_layer)
		$PatrolEncounter._panel_moved(bounds, stool.collision_layer)

func _nearby_fixture(action_target:Node2D)->Variant:
	if action_target is ThinHook or action_target is SceneFurnishing:return action_target
	if action_target and action_target.get_parent() is Fixture:return action_target.get_parent()
	if action_target is Fixture:return action_target
	var nearby:=_nearby()
	for reader in nearby.readers:
		if reader.in_front(player):return reader
	if not action_target and _nearby_target:
		if _nearby_target is Fixture:
			var site := nearby_crevice()
			if site:return site
		return _nearby_target
	var native:Variant=super(action_target)
	if native!=null and not native is Rect2:return native
	var closest:Node2D=null
	var best:=INFO_RANGE
	for prop in nearby.scenery:
		var bounds:Rect2=prop.survey_bounds()
		var at:=player.position.clamp(bounds.position,bounds.end)
		var distance:=player.position.distance_to(at)
		if distance<best and perception.target_anchor(prop,bounds)!=Vector2.INF:
			closest=prop
			best=distance
	if closest:return closest
	if native!=null:return native
	for wall in nearby.walls:
		var distance:=player.position.distance_to(player.position.clamp(wall.position,wall.end))
		if distance<=best and perception.target_anchor(wall,wall)!=Vector2.INF:
			best=distance
			native=wall
	return native

func nearest_container_or_duct()->Node2D:
	var best:Node2D
	var dist:=CONTAINER_RANGE
	var p:=player.global_position
	var nearby:=_nearby()
	for prop in nearby.containers:
		var contact:=prop.nearest(p)
		var d:=contact.distance_to(p)
		if d<dist and $RoomSight.clear_between(p,contact):
			dist=d
			best=prop
	for vent in nearby.ducts:
		var d:=p.distance_to(vent.global_position)
		if d<dist and d<=INFO_RANGE and vent.in_front(p) and vent.aligned(p) and $RoomSight.clear_between(p,vent.global_position):
			dist=d
			best=vent
	return best

func _container_changed(fixture:Openable)->void:
	var box:=fixture.get_parent() as Fixture
	if not fixture.opened or not box or not box.searchable or box.opened_once:
		super(fixture)
		return
	box.opened_once=true
	var loud := false
	if Terms.rank("chest") and Terms.count("chest")<2 and box.room!=Rooms.START and box.kind!="safe" and not box.passcode and not box.loot.any(func(item):return item.key_for!=&""):
		if drop_rng.randf()<Terms.factor("chest"):
			var triggered := false
			for site in [&"ankle",&"wrist",&"sole",&"toes"]:
				if player.body.is_worn(site) or player.body.covered_for_tools(site) or player.body.fitting_blocked(site): continue
				$PatrolEncounter.alert._fit_limb(player.body,site,drop_rng,false,false,false,2)
				if player.body.is_worn(site):
					triggered = true
					break
			if not triggered and not Terms.old_run():
				loud = true
				triggered = true
			if triggered:
				Terms.use("chest")
				player.action_reported.emit("触发了箱盖机关",&"enemy")
	if loud:
		player.emit_noise(Actor.NoiseCue.BRACE_LARGE,fixture.handle_toward(player.global_position),false)
	else:
		super(fixture)
	total+=1
	_refresh_counter()
	counter.pulse_open()

func _report_open(fixture:Openable)->void:
	var box:=fixture.get_parent() as Fixture
	if not box:
		super(fixture)
	elif (fixture.is_gripped() or (box.passcode and fixture.opened)) and not player.being_escorted:
		player.action_reported.emit(tr("打开了%s" if fixture.opened else "关上了%s") % box.title(),&"open")

func _handle_name(fixture:Openable)->String:
	if fixture.get_parent() is Fixture:return "柜门把手"
	return super(fixture)

func _interaction_recovery(target:Node2D)->Actor.Recovery:
	if target is SceneFurnishing and deployments.placed.has(target):return Actor.Recovery.ACTION
	if target is Stool:return Actor.Recovery.REST
	if target is ThinHook:return Actor.Recovery.REST if target.can_release(player) else Actor.Recovery.CRAWL
	return super(target)

func _nearest_interaction(pointer_world:Vector2,precise:bool)->Node2D:
	# Release the player's latch before considering a pickup at the same spot.
	for prop in _nearby().scenery:
		if not prop is ThinHook or not prop.attached_to(player):continue
		if pointer_world!=Vector2.INF and not prop.survey_bounds().grow(2).has_point(pointer_world):continue
		if interaction_slot(prop)==ThinHook.RELEASE_SLOT:return prop
	var native:=super(pointer_world,precise)
	if player.restraint_controls:return native
	var stage:=player.recovery_stage()
	# A spring covers a wider area than a handle or a search contact.
	var spring:=native as ManaSpring
	var origin:=player.global_position
	var spring_distance:=INF
	if spring:
		if pointer_world==Vector2.INF and player.mana_room>0.000001:
			spring_distance=origin.distance_squared_to(spring.global_position)
		native=_nearest_openable(pointer_world,precise) if stage>=Actor.Recovery.ACTION else null
		if native and not native.get_parent() is Fixture:
			if pointer_world!=Vector2.INF:
				if native.points_at_handle(pointer_world):return native
			elif origin.distance_squared_to(native.handle_toward(origin))<=spring_distance:
				return native
			native=null
	var preferred:=native.get_parent() if native else null
	if native and not preferred is Fixture:
		# Only a deliberate list selection can take priority over a nearby drop.
		if pointer_world!=Vector2.INF or not _chosen_loot or native not in pickup_choices:return native
		preferred=contents_panel.source
		if not preferred or _chosen_loot not in preferred.loot:return native
	if not native:
		for prop in _nearby().scenery:
			if not prop is ThinHook and not prop is Stool and not (prop is SceneFurnishing and (prop.kind=="monitor-console" or deployments.placed.has(prop))):continue
			if stage<Actor.Recovery.ACTION and stage<_interaction_recovery(prop):continue
			if pointer_world!=Vector2.INF and not prop.survey_bounds().grow(2).has_point(pointer_world):continue
			if spring and origin.distance_squared_to(prop.interaction_point())>spring_distance:continue
			if interaction_slot(prop)>=0:return prop
	if stage<Actor.Recovery.ACTION:return spring
	var best:Fixture
	var best_item:Actor.Item
	# A deliberate handle click still closes an open box. The action key searches it first.
	if native and pointer_world!=Vector2.INF and native.points_at_handle(pointer_world):return native
	var distance:=INF
	for prop in _nearby().containers:
		# A click on the box body opens its details, even outside the handle.
		if spring and precise and prop.survey_bounds().has_point(pointer_world):spring=null
		if native and pointer_world==Vector2.INF and preferred!=prop:continue
		if not prop.door.opened or prop.global_position.distance_squared_to(origin)>SEARCH_RANGE**2:continue
		var item:=_search_candidate(prop)
		if not item:continue
		for i in Fixture.CONTACTS[prop.kind].size():
			var at:=prop.to_global(Fixture.CONTACTS[prop.kind][i])
			var d:=origin.distance_squared_to(at) if pointer_world==Vector2.INF else prop.display_contact(at).distance_squared_to(pointer_world)
			if d>=distance or (pointer_world!=Vector2.INF and d>7.0**2):continue
			if accessible_slot(prop,at,item)<0:continue
			best=prop
			best_item=item
			best.selected_contact=i
			distance=d
	if best and best_item!=_box_item(best):_chosen_loot=best_item
	if best:return best
	if spring and pointer_world==Vector2.INF and native and native.opened:return spring
	return native if native else spring

func _box_item(box:Fixture)->Actor.Item:
	if box.loot.is_empty():return null
	return _chosen_loot if _chosen_loot and _chosen_loot in box.loot else box.loot.front()

func _search_candidate(box:Fixture)->Actor.Item:
	var preferred:=_box_item(box)
	# Only a matching stack can be taken when an ordinary item won't fit.
	var checked:=false
	for item in box.loot:
		if item==preferred or not item.stackable() or player.inventory.stack_slot(item)<0:continue
		if not checked and _listed_slot(box,preferred)>=0:return preferred
		checked=true
		if _listed_slot(box,item)>=0:return item
	return preferred

func _interaction_item(target:Node2D,slot:int)->Actor.Item:
	if target==supplies:return supplies.item
	if target is Fixture:return _box_item(target)
	return super(target,slot)

func _contents_input(event:InputEvent)->void:
	if event is InputEventMouseButton and cycle_pickup_wheel(event,contents_panel.source):
		contents_panel.accept_event()

func _cycle_target(target:Node2D,step:int,scope:Node2D)->bool:
	var box:=contents_panel.source
	if not box or (scope and scope!=box) or (target!=box and target not in pickup_choices):
		return super(target,step,scope)
	# Wheel stays in its list. The keyboard walks the ground pile, then the open box.
	var ground:=0 if scope else pickup_choices.size()
	var count:=ground+box.loot.size()
	var start:=ground+box.loot.find(_box_item(box)) if target==box else pickup_choices.find(target)
	if scope and target!=box:start=-1 if step>0 else count
	for offset in range(1,count+1):
		var index:=posmod(start+step*offset,count)
		if index==start:return false
		if index<ground:
			_chosen_loot=null
			_chosen_pickup=pickup_choices[index]
			return true
		var item:=box.loot[index-ground]
		if _listed_slot(box,item)>=0:
			_chosen_pickup=null
			_chosen_loot=item
			return true
	return false

func accessible_slot(prop:Fixture,at:Vector2,item:Actor.Item=null)->int:
	var slot:=prop.search_slot(player,at,item if item else _box_item(prop))
	if slot<0 or not $RoomSight.clear_between(player.global_position,at):return -1
	return slot if prop.clear_to(player,at) else -1

func interaction_slot(target:Node2D,nudge:=false)->int:
	if target==supplies:return -1 if nudge else supplies.valid_slot()
	if target is SceneFurnishing:
		if nudge or player.locked or player.restraint_controls:return -1
		if deployments.placed.has(target):return deployments.pickup_slot(target)
		if target is Stool:
			if get_tree().paused or not player.can_sit_on(target):return -1
			for door in _local_openables():
				if door in door_names and door.blocks_seat(target.global_position, target.radius):return -1
			return 0
		if target.kind!="monitor-console":return -1
		if $PatrolEncounter.security.command>=0 or get_tree().paused:return -1
		var bounds:Rect2=target.survey_bounds()
		var at:=player.global_position.clamp(bounds.position,bounds.end)
		return 0 if player.global_position.distance_to(at)<=INFO_RANGE and $RoomSight.clear_between(player.global_position,at) else -1
	if target is ThinHook:
		if nudge or player.locked or player.restraint_controls or target.is_queued_for_deletion():return -1
		if player.posture_target>=0 or get_tree().paused:return -1
		if target.can_release(player):return ThinHook.RELEASE_SLOT
		return 0 if target.can_use(player) else -1
	if target is Fixture:
		var at:Vector2=target.interaction_point()
		if nudge or player.locked or player.restraint_controls:return -1
		return accessible_slot(target,at)
	return super(target,nudge)

func _quick_search(target:Node2D,slot:int)->bool:
	return target is Fixture and Actor.Inventory.is_hand(slot) and player.free_to_open()

func needs_hold(target:Node2D,slot:int=interaction_slot(target))->bool:
	return not _quick_search(target,slot) and super(target,slot)

func try_interact(target:Node2D,source:StringName,nudge:=false,finger:=-1)->bool:
	var opening:bool=target is Openable and not target.has_lock and not target.opened and not target.is_gripped()
	if not super(target,source,nudge,finger):return false
	if opening:
		var lowering:bool=player.crouch_pickup.get("target")==target
		var slot:int=player.crouch_pickup.slot if lowering else player.inventory.handle_slot
		if target.can_quick_open(player,slot) and (lowering or player.grip_owner()==target):
			quick_open.begin(target,source,finger,lowering)
	return true

func _hold_duration(target:Node2D,slot:int,nudge:=false)->float:
	if target==supplies:return supplies.seconds()
	if target is ThinHook or target is SceneFurnishing:return 0.0
	if _quick_search(target,slot):return quick_open.SEARCH_SECONDS*player.action_time_factor()
	if target is Fixture:return 1.05*player.action_time_factor()
	return super(target,slot,nudge)

func _interaction_line(target:Node2D,slot:int,cue:StringName,done:bool)->String:
	if target==supplies:return supplies.notice(done)
	if target is Fixture:return tr("已搜空%s" if done else "正在搜索%s") % target.title()
	if cue==&"unlock" and target.get_parent() is Fixture:
		return tr("你解开了%s的锁" if done else "你正在尝试解开%s的锁") % target.get_parent().title()
	return super(target,slot,cue,done)

func _finish_interaction(target:Node2D,slot:int,source:StringName,displacement:=Vector2.ZERO,nudge:=false)->bool:
	if target==supplies:return supplies.finish(slot)
	if target is SceneFurnishing and deployments.placed.has(target):return not nudge and deployments.recover(target,slot)
	if target is Openable and not target.passcode.is_empty():
		if get_tree().paused or nudge or slot<0 or interaction_slot(target)!=slot:return false
		var keypad:=preload("res://factory/vault_keypad.gd").new()
		keypad.stage=self
		keypad.door=target
		keypad.wrong_code.connect($PatrolEncounter.trigger_alarm.bind(target.interaction_point(),6,"密码错误"))
		ui.add_child(keypad)
		return true
	if target is SceneFurnishing:
		if slot!=0 or interaction_slot(target,nudge)!=slot:return false
		if target is Stool:
			player.sit_on(target)
			return true
		var terminal:=preload("res://factory/security_terminal.gd").new()
		terminal.security=$PatrolEncounter.security
		ui.add_child(terminal)
		return true
	if target is ThinHook:
		if slot<0 or interaction_slot(target,nudge)!=slot:return false
		if slot==ThinHook.RELEASE_SLOT:
			target.release()
			player.action_reported.emit("已脱钩",&"release")
			player.action_resolved.emit(true)
			return true
		return $Overlay/Location.use_hook(target)
	if target is CabinetTrack and target.needs_crouch(player):
		return player.begin_crouch_interaction(target,null,slot,source)
	if target is Pickup and not nudge and target.item and player.can_crouch_pickup(slot,target.item.height):
		return player.begin_crouch_interaction(target,target.item,slot)
	if not target is Fixture:return super(target,slot,source,displacement,nudge)
	if slot<0 or interaction_slot(target,nudge)!=slot:return false
	if target.loot.is_empty():return false
	var item:=_box_item(target)
	# A row tap is a one-off choice. Keyboard searches advance along the list.
	if source==&"":_chosen_loot=null
	return _receive_from_box(target,item,slot)

func _listed_slot(box:Fixture,item:Actor.Item,select_contact:=false)->int:
	var slot:=-1
	var prefer_hand:=player.hands_free_for_pickup()
	var contacts:Array=Fixture.CONTACTS[box.kind]
	for i in contacts.size():
		var candidate:=accessible_slot(box,box.to_global(contacts[i]),item)
		if candidate<0:continue
		var hand:=prefer_hand and Actor.Inventory.is_hand(candidate)
		if slot>=0 and not hand and candidate!=player.inventory.selected:continue
		slot=candidate
		if select_contact:box.selected_contact=i
		if hand or (not prefer_hand and slot==player.inventory.selected):break
	return slot

func _present_box_items(box:Fixture)->int:
	var bag:=player.inventory
	var full:=not bag.has_empty_slot()
	var ready:=player.recovery_stage()>=Actor.Recovery.ACTION
	# Items in the same box share contact height and reach for each stack destination.
	var slots:Dictionary[int,int]={}
	var count:=0
	for item in box.loot:
		var stack:=bag.stack_slot(item)
		if not slots.has(stack):slots[stack]=_listed_slot(box,item) if ready else -1
		var slot:=slots[stack]
		if slot>=0:count+=1
		contents_panel.show_slot(item,slot>=0,bag,player.pickup_stack(item,slot) if slot>=0 else stack)
	contents_panel.full_hint.visible=ready and full and count==0
	return count

func _sync_box_prompt(target:Node2D)->void:
	var box:=contents_panel.source
	if not box:return
	# Share one selection with the HUD. Reach changes on physics ticks, inventory
	# and pocket affordability can change between two ticks.
	var pocket:=player.can_access_pocket()
	if _box_options<0 or pocket!=_box_pocket_available:
		_box_options=_present_box_items(box)
		_box_pocket_available=pocket
	var searching:=hold_target==box
	var active:=searching or target==box
	var keyboard:bool=not $InputDevice.using_touch and not $InputDevice.using_gamepad
	var can_cycle:=_box_options>0 and (not pickup_choices.is_empty() or (active and _box_options>1))
	contents_panel.mark(_box_item(box) if active else null,hold_progress() if searching else -1.0,can_cycle and not searching and not $InputDevice.using_gamepad,keyboard)

func _can_select_listed_item(box:Fixture,item:Actor.Item)->bool:
	if get_tree().paused or not is_processing_unhandled_input() or player.locked or player.restraint_controls or player.escape.target or aimed_spell:return false
	if bed.transferring or player.transfer_destination>=0 or player.posture_target>=0 or hold_target:return false
	if not is_instance_valid(box) or contents_panel.source!=box or not box.loot.has(item):return false
	return nearest_container_or_duct()==box and _can_view_contents(box)

func _inspect_listed_item(box:Fixture,item:Actor.Item)->void:
	if _can_select_listed_item(box,item):
		var locations:Dictionary[Actor.Item,String]={}
		for entry in box.loot:locations[entry]=box.title()
		$Overlay/Location.detail_window.show_items(item,locations,contents_panel,box.contact_height())

func _take_listed_item(box:Fixture,item:Actor.Item)->void:
	if not _can_select_listed_item(box,item):return
	var bag:=player.inventory
	var reason:=""
	if bag.handle_slot>=0:reason="先松开把手"
	elif player.recovery_stage()<Actor.Recovery.ACTION:reason=player.recovery_block(Actor.Recovery.ACTION)
	elif not bag.has_empty_slot() and bag.stack_slot(item)<0:reason="道具栏已满"
	else:
		if _listed_slot(box,item,true)>=0:
			_chosen_loot=item
			try_interact(box,&"")
			return
		reason="先蹲下或坐下" if box.contact_height()==Actor.Item.Height.LOW and player.posture==Actor.Posture.STANDING else "够不到，调整位置或姿势"
	contents_panel.blocked(item)
	_blocked(reason)
	player.action_resolved.emit(false)

func _finish_crouch_pickup(request:Dictionary)->void:
	var target:Node2D=request.target if is_instance_valid(request.target) else null
	var item:Actor.Item=request.item
	var slot:int=request.slot
	var bag:=player.inventory
	var valid:=target!=null and not target.is_queued_for_deletion() and target.is_visible_in_tree()
	if valid and player.recovery_stage()>=Actor.Recovery.ACTION and not player.locked and not player.restraint_controls and player.body.trait_of("arm_bound")==0 and bag.selected==request.selected and (not item or player.can_take_item(slot,item)):
		if target is CabinetTrack:
			if not target.has_lock and interaction_slot(target)==slot and $RoomSight.sees(target.interaction_point()) and super._finish_interaction(target,slot,request.source):
				return
		elif target is Fixture and target.loot.has(item):
			for point:Vector2 in Fixture.CONTACTS[target.kind]:
				if accessible_slot(target,target.to_global(point),item)==slot and _receive_from_box(target,item,slot):
					return
		elif target is Pickup and target.item==item and $RoomSight.sees(target.interaction_point()) and interaction_slot(target)==slot:
			if _finish_interaction(target,slot,&""):
				return
	_blocked("没能拿到物品" if item else "没能抓住把手")
	player.action_resolved.emit(false)

func _receive_from_box(target:Fixture,item:Actor.Item,slot:int)->bool:
	if player.can_crouch_pickup(slot,target.contact_height()):
		return player.begin_crouch_interaction(target,item,slot)
	if not player.receive_pickup(item,slot,target.contact_height()):
		return false
	finish_box_pickup(target,item)
	return true

func finish_box_pickup(target:Fixture,item:Actor.Item,consumed:=false)->void:
	var index:=target.loot.find(item)
	if index<0:return
	target.loot.remove_at(index)
	if _chosen_loot==item:
		_chosen_loot=null
		if not consumed and not target.loot.is_empty():
			var next:=target.loot[mini(index,target.loot.size()-1)]
			if _listed_slot(target,next)>=0:_chosen_loot=next
	target.searched=target.loot.is_empty()
	target.item_taken.emit(item)
	target.queue_redraw()
	perception.observe(item)
	perception.contents_changed(target)
	if consumed:return
	var status := "已搜空" if target.searched else "箱内还有物品"
	var brief := item.localized_name() + (tr(" · 已搜空") if target.searched else "")
	player.report_action(tr("%s · 找到%s · %s") % [target.title(),item.localized_name(),tr(status)], &"take", item, brief)
	player.action_resolved.emit(true)

func _refresh_counter()->void:
	_shown_inspection=$PatrolEncounter.inspection_seconds
	counter.display($PatrolEncounter,debug_factory,total,containers.size())

func open_map()->void:
	if Terms.rank("map"):return
	if escaped or get_tree().paused or player.restraint_controls or not is_processing_unhandled_input():return
	_cancel_hold()
	_show_overview()

func _show_overview()->void:
	$Sight.sync_exploration()
	$RoomSight.memory.upload()
	overview.follow(player.position,player.marker.global_rotation,player.posture,player.body)
	overview.show()
	overview.queue_redraw()
	get_tree().paused=true

func _input(event:InputEvent)->void:
	if get_tree().paused:return
	quick_open.input(event,player)
	if event is InputEventKey and event.pressed and not event.echo and Keys.matches(event, &"map"):
		if player.restraint_controls:return
		open_map()
		get_viewport().set_input_as_handled()
		return
	super(event)

func _preview_duct(subject: Node2D) -> void:
	if subject is WallVent and not perception.known.has(subject.other):
		remember_duct(ducts.find(subject) >> 1)

func remember_duct(pair: int) -> void:
	perception.observe(ducts[pair*2])
	perception.observe(ducts[pair*2+1])
	landmarks.remember_duct(pair,ducts,$Floor.active_plan.ducts)

# Consume the intended scoot after collision has resolved. Actual velocity is zero
# when the player is already against the grille. A teleport must not count as travel.
func _advance_duct() -> void:
	var motion := _duct_motion
	_duct_motion = Vector2.ZERO
	if player.capture_arm:return
	if _duct_arrival or _blocked_duct:
		var keys := player.movement_keys()
		var stick := player.movement_stick()
		if keys.is_zero_approx() and stick.is_zero_approx() and not player.pointer_steering:
			_duct_arrival = null
			_blocked_duct = null
	if motion.is_zero_approx() or player.posture != Actor.Posture.SUPINE: return
	if player.locked or player.restraint_controls or player.posture_target >= 0 or player.escape.target or player.recovery_stage()<Actor.Recovery.CRAWL: return
	if player.inventory.handle_slot >= 0 or player.transfer_destination >= 0 or hold_target: return
	var direction := motion.normalized()
	if _duct_arrival and (direction.dot(_duct_arrival.normal) > -0.5 or not _duct_arrival.touching(player)):
		_duct_arrival = null
	for vent: WallVent in _nearby().ducts:
		if not vent.opened or vent == _duct_arrival or direction.dot(vent.normal) > -0.5: continue
		if not vent.touching(player) or not $RoomSight.clear_between(player.global_position,vent.global_position): continue
		var landing: Vector2 = vent.other.landing(player)
		if landing == Vector2.INF:
			if _blocked_duct != vent: _blocked("管道出口被挡住了")
			_blocked_duct = vent
			return
		_blocked_duct = null
		_duct_arrival = vent.other
		player._interrupt_movement()
		player.global_position = landing
		# Only a successful traversal opens the far side.
		if not _duct_arrival.opened:
			_duct_arrival.remove_grille()
			perception.survey_changed.emit()
		var pair:=ducts.find(vent) >> 1
		remember_duct(pair)
		if Terms.rank("vent_noise") and run_seconds>=vent_ready.get(pair,0.0):
			vent_ready[pair]=run_seconds+15.0
			player.emit_noise(Actor.NoiseCue.VENT,_duct_arrival.global_position)
		player.action_reported.emit("穿过了通风管道", &"info")
		_nearby_target=null
		camera.reset_smoothing()
		camera.force_update_scroll()
		return

func _can_view_contents(box:Fixture)->bool:
	return box and box.contents_in_front(player) and perception.target_anchor(box,box.survey_bounds())!=Vector2.INF

func _use_target()->Actor.Item:
	if escaped or get_tree().paused or not is_processing_unhandled_input() or player.restraint_controls or player.busy_for_action() or aimed_spell or hold_target or player.transfer_destination>=0:return null
	var bag:=player.inventory
	var selected:=bag.item_at(bag.selected)
	if selected and deployments.supports(selected):return selected
	if selected is Remote and bag.can_use_slot(bag.selected):return selected
	if bag.handle_slot<0:
		var supply:=supplies.offer()
		if supply:return supply
	_sync_nearby_items()
	var nearest:GroundPickup
	for pickup in _near_pickups:
		if not pickup is GroundPickup or not pickup.item is Remote or not pickup.can_press(player): continue
		if pickup==_chosen_pickup: return pickup.item
		if not nearest or player.global_position.distance_squared_to(pickup.global_position)<player.global_position.distance_squared_to(nearest.global_position):
			nearest=pickup
	if nearest: return nearest.item
	for slot in Actor.Inventory.Slot.values():
		var held:=bag.item_at(slot)
		if held is Remote and bag.can_use_slot(slot): return held
	return null

func _remote_target()->Remote:
	return _use_target() as Remote

func _sync_remote()->void:
	var item:=_use_target()
	var label:="" if not item or item is Remote else ("放置" if deployments.supports(item) else supplies.label())
	$Overlay/Location/InventoryBar.show_use(item,run_seconds,label)

func _use_remote()->void:
	var item:=_use_target()
	if not item:return
	if deployments.supports(item):
		if deployments.use(player.inventory.selected):
			_stop_absorption()
			player.voluntary_action.emit()
			player.action_resolved.emit(true)
			_sync_remote()
		return
	if not item is Remote:
		supplies.begin()
		return
	var remote:=item as Remote
	if remote.cooldown_left(run_seconds):return
	var used:=player.apply_remote(remote.rarity==Loot.Item.Rarity.RARE,drop_rng)
	if used:
		remote.ready_at=run_seconds+remote.COOLDOWN
		_stop_absorption()
		player.voluntary_action.emit()
		_sync_remote()
	player.action_resolved.emit(used)

func _unhandled_input(event:InputEvent)->void:
	if (event is InputEventMouseButton or event is InputEventKey) and annotations.wheel.begin(event,false):
		get_viewport().set_input_as_handled()
		return
	if not aimed_spell and not throw_button.button_pressed and event is InputEventMouseButton and event.is_action_pressed("move_to_pointer"):
		if $PatrolEncounter.select_decoy(get_canvas_transform().affine_inverse()*event.position):
			get_viewport().set_input_as_handled()
			return
		if player.steering_decoy:
			_begin_steering(event)
			get_viewport().set_input_as_handled()
			return
		if lines and lines.inspect_at(event.position):
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("use_remote"):
		_use_remote()
		get_viewport().set_input_as_handled()
		return
	super(event)

func _physics_process(delta:float)->void:
	player.build.progress.check_balance()
	_advance_duct()
	quick_open.advance(player,delta)
	super(delta)
	player.marker.sync_table_visual()
	_sync_remote()
	if not _pending_closures.is_empty():_close_after_custody()
	_scan_drops(delta)
	for gate in readers:
		if gate!=exit_gate:gate.advance(delta,player)
	annotations.scan_doors()
	_nearby_target=nearest_container_or_duct() if not player.locked and not player.restraint_controls else null
	var hud:Control=$Overlay/Location
	var box:=_nearby_target as Fixture
	var previous:Fixture=contents_panel.source
	var anchor:Rect2=hud.console.map_header.get_rect()
	anchor.end.x=hud.console.tab.position.x-8
	contents_panel.display(box if _can_view_contents(box) else null,anchor)
	if quick_open.browsing:
		quick_open.finish_browsing(player,contents_panel.source,_moving_to_interact())
	if previous!=contents_panel.source and (not contents_panel.source or _chosen_loot not in box.loot):_chosen_loot=null
	_box_options=-1
	if previous!=contents_panel.source and perception.selected>=0:
		var inspected:Variant=perception.findings[perception.selected].key
		if inspected is Fixture and (inspected==previous or inspected==contents_panel.source):
			perception.survey_changed.emit()
	if not debug_factory and _shown_inspection!=$PatrolEncounter.inspection_seconds:_refresh_counter()
	_update_minimap(hud)
	if not escaped and (not exit_gate.verification_time.is_valid() or exit_gate.phase!=AccessDoor.Phase.SECURED) and exit_gate.to_local(player.global_position).y < -21.8*MapFloor.PLAN_SCALE and $Floor.location_at(player.position)==exit_gate.get_meta(&"room"):
		_finish_escape()
	if not escaped and not hardcore and not debug_factory and run_seconds >= _next_autosave:
		# Let movement, custody and inventory changes finish before taking the snapshot.
		_save_interval.call_deferred()

func _save_interval() -> void:
	if not is_inside_tree() or escaped or not RunState.blocked(self,true).is_empty(): return
	var error := RunState.autosave(self)
	if error.is_empty():
		_next_autosave = (floorf(run_seconds / AUTOSAVE_INTERVAL) + 1.0) * AUTOSAVE_INTERVAL
	else:
		_next_autosave = run_seconds + 30.0
		player.action_reported.emit(tr(error),&"blocked")

func _update_minimap(hud:Control)->void:
	mission.visible=not player.restraint_controls and is_processing_unhandled_input() and not hud.event_log.expanded
	minimap.visible=mission.visible and not Terms.rank("map")
	minimap.arrange(hud.console,mission)
	minimap.follow(player.position,player.marker.global_rotation)

func _finish_escape(by_circle := false)->void:
	if escaped:return
	escaped=true
	_cancel_hold()
	get_tree().paused=true
	var slots := player.build.skill(&"pyramid") if by_circle else Actor.Inventory.MAX_POCKETS
	var carried:=Progress.Cargo.new(player.inventory,exit_gate.access_code,slots)
	carried.custody_count = custody_count
	var boss = $PatrolEncounter.iron_unit
	carried.iron_at_gate = not by_circle and not debug_factory and boss != null and boss.health<=0
	if not by_circle and $Overlay/Location.hero_voice.moment(&"escaped"):
		report.exit_line = preload("res://factory/action_barks.gd").MOMENTS[&"escaped"]
		if player.body.trait_of("mouth_bound") > 0: report.exit_line = "唔……（出来了。）"
	carried.bonus = Progress.Bonus.new(player,$PatrolEncounter.alert.value,hardcore,$Overlay/Location/BodyInspector.names_by_point)
	if by_circle:
		_return_by_circle.call_deferred(carried)
		return
	report.present(player.build.progress,carried,$PatrolEncounter.alert.value,total,debug_factory,run_seconds,initial_alert,hardcore)

func _return_by_circle(carried: Progress.Cargo) -> void:
	const Passage := preload("res://factory/scene_passage.gd")
	var tree := get_tree()
	var trip := {"actor":RunState._actor(player),"family":player.body.primary_family,"prone":player.k9_prone,
		"cargo":carried,"profile":player.build.progress,"alert":$PatrolEncounter.alert.value,"boxes":total,
		"term_revision":0 if Terms.old_run() else Terms.REVISION,"terms":Terms.active.duplicate(),"debug":debug_factory,"seconds":run_seconds,"initial":initial_alert,"hard":hardcore}
	if await Passage.change(tree,Passage.HOME,Passage.Journey.TELEPORT) == OK:
		tree.set_meta(Passage.CIRCLE_RETURN,trip)
	else:
		escaped=false
		exit_circle._interrupt()
		tree.paused=false
		player.action_reported.emit("传送失败",&"blocked")
