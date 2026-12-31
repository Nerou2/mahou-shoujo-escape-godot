extends StaticBody2D

const Furnishing := preload("res://pixel_top/furnishing.gd")
const Options := preload("res://factory/display_options.gd")
const TableArt := preload("res://pixel_top/foundry/sorting-table.png")
const ClassicTable := preload("res://pixel_top/furniture/sorting-table.svg")
const SafeLid := preload("res://pixel_top/storage/electronic-safe.svg")
const ClassicSafe := preload("res://pixel_top/storage/classic-safe.svg")
const Shadow:=preload("res://factory/ground_shadow.gd")
const FRAMES:={"locker-low":Vector2(2.37,1.02),"locker-tall":Vector2(.98,.86),"crate":Vector2(1.45,1.04),"toolbox":Vector2(1.02,.64),"safe":Vector2(1.12,1.21),"cart":Vector2(1.82,1),"rack":Vector2(1.78,.91),"divider":Vector2(1.82,.80)}
const SOLIDS:={"locker-low":Vector2(2.28,.86),"locker-tall":Vector2(.89,.72),"crate":Vector2(1.38,.98),"toolbox":Vector2(.94,.53),"safe":Vector2(1.02,1.03),"cart":Vector2(1.72,.90),"rack":Vector2(1.63,.80),"divider":Vector2(1.70,.68)}
const HEIGHT:={"locker-low":.98,"locker-tall":2.18,"crate":.92,"toolbox":.68,"safe":1.17,"cart":1.1,"rack":1.68,"divider":1.41}
const TITLES:={"locker-low":"平扁储物柜","locker-tall":"竖长储物柜","crate":"储物箱","toolbox":"工具箱","safe":"保险柜","cart":"货物推车","rack":"货架","divider":"隔板"}
const Actor := preload("res://player/player.gd")
# Local floor coordinates of the catches on the source models, at 40 units/metre.
const CONTACTS := {
	"locker-low": [Vector2(-6.5,18.92), Vector2(6.5,18.92)],
	"locker-tall": [Vector2(9.2,16.12)],
	"crate": [Vector2(-18,18.6), Vector2(18,18.6)],
	"toolbox": [Vector2(-10.4,10.68), Vector2(10.4,10.68)],
	"safe": [Vector2(8,20.4)]
}
const GRIP_HEIGHT := {"locker-low":.4932,"locker-tall":1.0644,"crate":.72,"safe":.58,"toolbox":.39}
var overhead := false
var height_projection := 0.0

func display_contact(at:Vector2)->Vector2:
	return at + Vector2.UP * float(GRIP_HEIGHT[kind]) * height_projection

const Openable:=preload("res://factory/openable.gd")
const HingedCabinet:=preload("res://cabinet_swing.gd")
var door:Openable
const DOORS:={"locker-low":"横移柜门","crate":"卷帘箱门","toolbox":"抽屉","safe":"厚钢柜门","locker-tall":"平开柜门"}

func install_door()->void:
	var size:=footprint.size*scale
	if kind in ["safe","locker-tall"] and not passcode:
		var leaf:=HingedCabinet.new()
		leaf.hinge=Vector2(size.x*.46,size.y*.5+2)
		leaf.leaf_size=Vector2(size.x*.92,2.2 if kind=="safe" else 1.6)
		leaf.handle_center=Vector2(-leaf.leaf_size.x*.78,1.2)
		leaf.round_knob=kind=="safe"
		leaf.height=contact_height()
		leaf.casts_floor_shadow=false
		leaf.visual_panel=preload("res://pixel_top/hinged-panel.png")
		leaf.visual_handle=preload("res://pixel_top/knob.png") if leaf.round_knob else preload("res://pixel_top/pull.png")
		door=leaf
	else:
		var leaf:=preload("res://cabinet_track.gd").new()
		leaf.size=size
		leaf.height=contact_height()
		leaf.drawer=kind=="toolbox"
		leaf.slatted=kind=="crate"
		leaf.fill=Color("#84989a") if kind=="locker-low" else (Color("#a28761") if kind=="crate" else Color("#996959"))
		door=leaf
	if kind=="safe":
		door.starts_locked=true
		door.pick_difficulty=tier
		door.pick_label="保险柜"
		door.passcode=passcode
		door.lock_kind=StringName("pin_"+room if passcode else "safe_%s_%d" % [room,safe_number])
	door.scale=Vector2.ONE/scale
	door.collision_layer=1
	door.collision_mask=0
	door.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(door)
	door.open_changed.connect(queue_redraw)
	item_taken.connect(_on_item_taken)
	_reach_ray=null

var selected_contact := 0
var picture:Texture2D
var footprint:Rect2
var table:Furnishing
var solid_bounds:Rect2
var frame:Rect2
var kind:String
var room: String
var safe_number := 0
var passcode := ""
var tier := 1
signal item_taken(item: Actor.Item)
signal restocked
var loot: Array[Actor.Item] = []
var _pickup_pulse := 0.0
# Track actual loot, not row positions: pickups and surveys can change row order.
var seen_loot := {}
var contents_seen: bool:
	get: return not loot.is_empty() and loot.all(has_seen)
var opened_once := false
var searched:=false
var searchable:=false

func has_seen(item: Actor.Item) -> bool:
	return seen_loot.has(item)

# Keep equal grades in their original order, including priority keys.
static func order_by_grade(entries: Array) -> void:
	for i in range(1, entries.size()):
		var entry = entries[i]
		var at := i
		while at > 0 and entries[at - 1].rarity > entry.rarity:
			entries[at] = entries[at - 1]
			at -= 1
		entries[at] = entry

func _ready() -> void:
	set_process(false)

func _on_item_taken(_item: Actor.Item) -> void:
	_pickup_pulse = 1.0
	set_process(true)
	queue_redraw()

func _process(delta: float) -> void:
	_pickup_pulse = maxf(0.0, _pickup_pulse - delta / 0.45)
	if _pickup_pulse == 0.0: set_process(false)
	queue_redraw()

func safe_label()->String:
	return "%s%d号保险柜" % [room,safe_number]

func title()->String:
	if passcode:return tr("%s电子保险箱") % tr(room)
	return tr("%s%d号保险柜") % [tr(room),safe_number] if kind=="safe" else tr(TITLES[kind])

func prepare(id:String,can_search:bool,fit:=Vector2.ONE,table_size:=Vector2.ZERO)->void:
	kind=id
	searchable=can_search
	picture=(SafeLid if Options.foundry else ClassicSafe) if passcode else load("res://prop-art/"+id+".png")
	var visual:Vector2=FRAMES[id]*40.0*fit
	var size:Vector2=SOLIDS[id]*40.0*fit
	footprint=Rect2(-size*.5,size)
	frame=Rect2(-visual*.5,visual)
	solid_bounds=footprint
	collision_layer=(7 if HEIGHT[id]>1 else 3) if can_search else Furnishing.height_range(id)
	if table_size!=Vector2.ZERO:
		# The supporting desk and its container form one solid and one survey target.
		table=Furnishing.new()
		table.kind="sorting-table"
		table.extent=table_size
		table.position=Vector2(table_size.x*.11,-(table_size.y-size.y)*.5+table_size.y*.065)
		table.collision_layer=0
		table.collision_mask=0
		add_child(table)
		solid_bounds=Rect2(table.position-table_size*.5,table_size)
		collision_layer=Furnishing.height_range(table.kind)
	collision_mask=0
	var shape:=RectangleShape2D.new()
	shape.size=solid_bounds.size
	var c:=CollisionShape2D.new()
	c.shape=shape
	c.position=solid_bounds.get_center()
	add_child(c)
	add_to_group(&"survey_fixtures")

var _reach_ray:PhysicsRayQueryParameters2D
var _reach_actor:RID

func clear_to(actor:Actor,at:Vector2)->bool:
	# The cabinet body and its installed panel keep their RIDs as the door moves.
	if not _reach_ray or _reach_actor!=actor.get_rid():
		_reach_actor=actor.get_rid()
		var ignored:Array[RID]=[get_rid(),_reach_actor]
		if door:
			ignored.append(door.get_rid())
			var panel:=door._gripped_panel()
			if panel!=door:ignored.append(panel.get_rid())
		_reach_ray=PhysicsRayQueryParameters2D.create(actor.global_position,at,1,ignored)
	_reach_ray.from=actor.global_position
	_reach_ray.to=at
	return get_world_2d().direct_space_state.intersect_ray(_reach_ray).is_empty()

func nearest(point:Vector2)->Vector2:
	return to_global(to_local(point).clamp(solid_bounds.position,solid_bounds.end))

func contact_height()->int:
	if table:return Furnishing.height_range(table.kind)
	return Actor.Item.Height.MEDIUM if kind in ["locker-tall","crate","safe"] else Actor.Item.Height.LOW

func interaction_point()->Vector2:
	return to_global(CONTACTS[kind][selected_contact])

func contains_pointer(point:Vector2)->bool:
	return display_contact(interaction_point()).distance_squared_to(point)<=7.0**2

func interaction_label(actor:Actor,slot:int)->String:
	return "蹲下搜索" if actor.can_crouch_pickup(slot,contact_height()) else "%s搜索" % actor.inventory.slot_label(slot)

func contents_in_front(actor:Actor)->bool:
	return not searched and door and door.opened and not door.has_lock and to_local(actor.global_position).y>=footprint.end.y

func search_slot(actor:Actor,at:Vector2,item:Actor.Item=null)->int:
	if actor.inventory.handle_slot>=0 or not contents_in_front(actor):
		return -1
	if actor.global_position.distance_squared_to(at)>Actor.Footprint.CONTACT_REACH**2:
		return -1
	if not item and not loot.is_empty():item=loot.front()
	var preferred:=actor.inventory.selected
	var hand:=actor.pickup_hand(item,contact_height(),at)
	if hand>=0:return hand
	if actor.inventory.can_receive(preferred,item) and actor.reaches_height(preferred,contact_height(),at):
		return preferred
	for slot:int in Actor.PICKUP_ORDER:
		if slot!=preferred and actor.inventory.can_receive(slot,item) and actor.reaches_height(slot,contact_height(),at):
			return slot
	return -1

func survey_bounds()->Rect2:
	return global_transform*solid_bounds

func _draw()->void:
	if table:
		draw_texture_rect(TableArt if Options.foundry else ClassicTable,solid_bounds,false)
		draw_rect(Rect2(footprint.position+Vector2(.8,.6),footprint.size),Color("#34261955"))
	elif not overhead and kind in ["crate","locker-low","rack"]:
		var outline:=footprint.grow(3.5)
		for x in [-1,1]:
			for y in [-1,1]:
				var p:=outline.size*.5*Vector2(x,y)
				draw_polyline(PackedVector2Array([p-Vector2(x*4,0),p,p-Vector2(0,y*3)]),Color("#c8bd94a8"),.65,true)
	if not overhead and not table:Shadow.paint(self,footprint.grow(-.8),HEIGHT[kind])
	if not passcode:
		draw_texture_rect(picture,frame,false)
	else:
		var led := Color("#77ffcd") if door.opened else Color("#ffbe63")
		if Options.foundry:
			draw_texture_rect(picture,footprint,false)
			var unit := footprint.size / picture.get_size()
			for i in 4:
				draw_rect(Rect2(footprint.position + Vector2(33+i*8,78)*unit,Vector2(6,4)*unit),led)
		else:
			draw_set_transform(Vector2.ZERO,-global_rotation,footprint.size/picture.get_size())
			draw_texture(picture,Vector2(-48,-48))
			for i in 4:
				draw_rect(Rect2(-15+i*8,-21,6,4),led)
			draw_set_transform(Vector2.ZERO)
	if not overhead and door and door.opened:
		var depth:=footprint.size.y*.30 if door is HingedCabinet else 4.0
		var lip:=Rect2(footprint.position.x+2,footprint.end.y-depth-1,footprint.size.x-4,depth)
		draw_rect(lip,Color("#29323a"))
		draw_line(lip.position,Vector2(lip.end.x,lip.position.y),Color("#657b7b"),.8)
		if depth>4:
			draw_rect(lip.grow(-1.2),Color("#46565b"))
			var shelf:=lip.position.y+depth*.54
			draw_line(Vector2(lip.position.x+2,shelf),Vector2(lip.end.x-2,shelf),Color("#81928a"),1.1)
	if _pickup_pulse > 0.0:
		var color := Color("#88efda") if searched else Color("#ffe39d")
		var offset := (1.0 - _pickup_pulse) * 5.0
		for x in [-1,1]:
			for y in [-1,1]:
				var at := Vector2(x,y) * (footprint.size * 0.5 + Vector2.ONE * offset)
				var ends := PackedVector2Array([at-Vector2(5*x,0),at,at-Vector2(0,4*y)])
				draw_polyline(ends, Color(0.09,0.13,0.18,_pickup_pulse), 1.9, true)
				draw_polyline(ends, Color(color,_pickup_pulse), 1.0, true)
	if searched:
		var corner := Vector2(footprint.end.x - 4, footprint.position.y + 4)
		draw_set_transform(corner, -global_rotation, Vector2.ONE * (1.0 + 0.5 * sin(PI * _pickup_pulse)))
		draw_circle(Vector2.ZERO,2.2,Color("#26373d"))
		draw_polyline(PackedVector2Array([Vector2(-1.25,0),Vector2(-.4,.8),Vector2(1.4,-1)]),Color("#96f2dc"),.7,true)
