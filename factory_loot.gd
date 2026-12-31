extends RefCounted

const Terms := preload("res://factory/terms.gd")

const Rooms := preload("res://factory/rooms.gd")
const Item = preload("res://items/item.gd")
const Fixture = preload("res://search_fixture.gd")
const Catalog := preload("res://items/catalog.gd")
const Draw := preload("res://items/draw.gd")
const BINS_PER_EXTRA_SUPPLY := 2
# Basis points (uncommon, rare). The common share is the remainder.
const LUCK_SHIFT := Vector2i(-250,500)
const Supplies := preload("res://player/star_pool.gd")
static var ROOM_STOCK := _room_stock()

# Names the online branch still uses. 联机分支合并后删.
const Wire = preload("res://items/slender_wire.tres")
const Saw = preload("res://items/rusty_saw.tres")
const Knife = preload("res://items/sharp_knife.tres")
const Oil = preload("res://items/squeeze_oil.tres")
const Card = Catalog.Card
const Key = Catalog.Key
const BindingKey = Catalog.BindingKey
const Capsule = preload("res://items/shock_capsule.tres")
const Remote := preload("res://items/remote.gd")
const Vaults := preload("res://factory/vaults.gd")
const Skills := preload("res://player/skills.gd")
static var RECORDINGS := Catalog.RECORDINGS
const LEGACY_RECORDINGS := Catalog.LEGACY_RECORDINGS
static var TOOLS := _tool_rows()
static var FILES := _file_rows()
static func tool(index:int)->Item: return Catalog.make(Catalog.ids("tool")[index])
static func document(index:int)->Item: return Catalog.make(Catalog.ids("paper")[index])
static func recording(skill:StringName,level:int)->Item: return Catalog.recording(skill,level)
static func garter()->Item: return Catalog.make(&"garter")
static func restraint_key()->Item: return Catalog.make(&"binding_key")
static func master_key()->Item: return Catalog.make(&"master_key")
static func key_for(label:String,lock_id:StringName)->Item: return Catalog.key_for(label,lock_id)
static func access_card(room:String,code:StringName)->Item: return Catalog.access_card(room,code)

# Template, name, uses, effect, time.
static func _tool_rows()->Array:
	var rows:=Catalog.ids("tool").map(func(id):
		var item:=Catalog.make(id)
		var row:=[Catalog.template(id),item.display_name,item.maximum_uses,item.effect_fraction,item.use_time_factor]
		row.make_read_only()
		return row)
	rows.make_read_only()
	return rows

static func _file_rows()->Array:
	var rows:=Catalog.ids("paper").map(func(id):
		var row:=[id,Catalog.make(id).display_name]
		row.make_read_only()
		return row)
	rows.make_read_only()
	return rows

static func _room_stock()->Dictionary:
	var rooms:={}
	for room:String in Rooms.with("stock"):
		var stock:Dictionary=Rooms.info(room).stock
		rooms[room]=Vector3i(stock.tape,stock.paper,stock.tool)/Catalog.PERCENT
	rooms.make_read_only()
	return rooms

static func place(bins:Array, item:Item, eligible:Array, excluded:Array=[])->void:
	var best:Fixture
	for bin:Fixture in bins:
		if (not eligible.is_empty() and bin.room not in eligible) or bin.room in excluded:continue
		if not best or bin.loot.size()<best.loot.size():best=bin
	assert(best != null)
	best.loot.append(item)

static func prepared_supplies(rank:int,run_seed:int)->Array[Item]:
	var items:Array[Item]=[]
	var rng:=RandomNumberGenerator.new()
	rng.seed=run_seed ^ 0x50524550
	for pool in [Supplies.COMMON,Supplies.UNCOMMON].slice(0,mini(rank,2)):
		items.append(Catalog.supply(Draw.one(pool,Catalog.weights(pool),rng)))
	if rank>=3:items.append(Catalog.prepared_needle())
	return items

# Preserve a usable final charge on tools whose base limit was reduced.
const OLD_LIMITS := {&"knife":10,&"shears":8,&"wire":3,&"picks":8}

static func restore_wear(item:Item, spent:int, dexterity:int, last_pick:bool)->void:
	var old_limit:int=OLD_LIMITS.get(item.supply_id,0)
	if last_pick and old_limit and spent==old_limit and item.supply_id in Catalog.ids("tool"):
		spent=Catalog.make(item.supply_id).maximum_uses
	item.uses_spent=spent
	item.apply_pick_limit(dexterity,last_pick)
	if spent>=item.maximum_uses and spent<old_limit:
		item.uses_spent=item.maximum_uses-1

static func stocked(key:String, dexterity:=0)->Item:
	var item:=Catalog.supply(key.get_slice("/",0))
	if not item:return null
	restore_wear(item,key.get_slice("/",1).to_int(),dexterity,key.get_slice("/",2)=="last")
	return item if item.uses_spent>=0 and item.remaining_uses>0 else null

static func enemy_key(rng:RandomNumberGenerator)->Item:
	return Catalog.make(&"master_key" if rng.randf()<0.2 else &"binding_key")

# Hundredths of a percentage point, taken from the common share.
static func media_bonus(initial_alert:int)->Vector2i:
	return Vector2i(4,2)*clampi(initial_alert,0,100)

static func roll_rarity(box_tier:int, roll:float, lucky:=false, media_alert:=0, hardcore:=false, danger:=0.0,rules=Catalog)->Item.Rarity:
	var result := rates(box_tier,lucky,media_alert,hardcore,danger,rules)
	var rare := result.y
	var uncommon := result.x
	var draw:=roundi(roll*100)
	if draw>=10000-rare: return Item.Rarity.RARE
	if draw>=10000-rare-uncommon: return Item.Rarity.UNCOMMON
	return Item.Rarity.COMMON

static func rates(box_tier:int,lucky:bool,media_alert:int,hardcore:bool,danger:float,rules=Catalog)->Vector2i:
	var score := Terms.effective(danger,hardcore)
	if rules != Catalog: return rules.rarity_rates(box_tier,lucky,media_alert,floori(score))
	var base: Array = Catalog.ODDS[box_tier-1]
	var limit: Array = Catalog.MAX_ODDS[box_tier-1]
	var bonus := media_bonus(media_alert)
	# Alert raises the starting odds. Luck applies after the danger curve, even at its cap.
	var progress := Terms.quality_step(score) / float(Terms.MAX_QUALITY)
	var start_u := mini(limit[1]*100,base[1]*100+bonus.x)
	var start_r := mini(limit[2]*100,base[2]*100+bonus.y)
	var odds := Vector2i(roundi(lerpf(start_u,limit[1]*100,progress)),roundi(lerpf(start_r,limit[2]*100,progress)))
	return odds + LUCK_SHIFT if lucky else odds

# Prefer local stock within the chosen rarity. Never reroll the rarity for an empty local pool.
static func _local_item(kind:String, room:String, rarity:Item.Rarity,rules=Catalog)->Item:
	var local:Array=rules.local(kind,room,rarity)
	return Catalog.make(Draw.one(local,rules.weights(local)))

# Map room weights into the existing reward bands before applying the alert bonus.
static func _room_roll(box:Fixture, slot:int, roll:int,rules=Catalog)->int:
	if box.room==Rooms.ARCHIVE and slot==0: return rules.VIDEO_END
	if box.room==Rooms.MONITOR and box.kind=="safe" and slot==0: return 0
	var stock:Dictionary=ROOM_STOCK if rules == Catalog else rules.ROOM_STOCK
	if not stock.has(box.room): return roll
	var weights:Vector3i=stock[box.room]
	if roll<weights.x: return 0
	if roll<weights.x+weights.y: return rules.VIDEO_END
	if roll<weights.x+weights.y+weights.z: return rules.TOOL_START
	return randi_range(rules.MEDIA_END,rules.TOOL_START-1)

static func _reward(room:String, rarity:Item.Rarity, roll:int,rules=Catalog)->Item:
	if roll<rules.VIDEO_END:
		return Catalog.recording(rules.TAPES[rarity-1].pick_random(),rarity)
	if roll<rules.MEDIA_END: return _local_item("paper",room,rarity,rules)
	var general:StringName=rules.general_at(rarity,roll-rules.MEDIA_END)
	if general and not rules.once(general): return Catalog.make(general)
	return _local_item("tool",room,rarity,rules)

# Roll the ordinary tool first. A relic then takes its place, at most one of each per run.
static func _box_reward(room:String, rarity:Item.Rarity, roll:int, found:Dictionary,rules=Catalog)->Item:
	var item:=_reward(room,rarity,roll,rules)
	var unique:StringName=rules.general_at(rarity,roll-rules.MEDIA_END)
	if not rules.once(unique) or found.has(unique): return item
	found[unique]=true
	return Catalog.make(unique)

# The gate card always starts in the ordinary safe of the monitoring room.
static func exit_safe(bins:Array)->Fixture:
	for box:Fixture in bins:
		if box.room==Rooms.MONITOR and box.kind=="safe" and box.passcode.is_empty(): return box
	return null

# One independent roll for a common document and one for a common recording in every ordinary box.
static func _add_common_media(bins:Array,gates:Dictionary,alert:int,run_seed:int,rules=Catalog)->void:
	var chances:Vector2=rules.common_media(alert)
	if chances==Vector2.ZERO: return
	# Keep the world RNG untouched and the rolls aligned across alert levels.
	var rng:=RandomNumberGenerator.new()
	rng.seed=run_seed ^ 0x4d45444941
	for box:Fixture in bins:
		if box.kind=="safe" or gates.has(box.room): continue
		var paper:=rng.randf()<chances.x
		var tape:=rng.randf()<chances.y
		var form_index:=rng.randi()
		var skill_index:=rng.randi_range(0,rules.TAPES[0].size()-1)
		if paper:
			var forms:Array=rules.local("paper",box.room,Item.Rarity.COMMON)
			# A room with no common paper of its own takes one of the two first common forms.
			if forms.is_empty() and rules != Catalog: forms=[&"packing",&"returns"]
			if forms.is_empty(): forms=Catalog.ids("paper").filter(func(id):return Catalog.rarity(id)==Item.Rarity.COMMON).slice(0,2)
			box.loot.append(Catalog.make(Draw.rolled(forms,rules.weights(forms),form_index)))
		if tape:
			box.loot.append(Catalog.recording(rules.TAPES[0][skill_index],Item.Rarity.COMMON))

static func populate(bins:Array, gates:Dictionary, debug_card:=false, lucky:=false, initial_alert:=0, hardcore:=false, run_seed:=0,rules=Catalog)->void:
	_supplied_stock(bins,gates,debug_card,lucky,initial_alert,hardcore,rules)
	_add_common_media(bins.filter(func(box):return box.passcode.is_empty()),gates,initial_alert,run_seed,rules)
	if rules == Catalog: note_handover(bins,gates)

# Read the initial stock only. Later confiscations must not turn the log into a tracker.
static func note_handover(bins:Array, gates:Dictionary)->void:
	var code:StringName = gates.get(Rooms.MONITOR,&"")
	if not code: return
	var home := ""
	var records:Array[Item] = []
	for box:Fixture in bins:
		for item:Item in box.loot:
			if item.key_for == code: home = box.room
			if item.document_id == &"shift": records.append(item)
	if home.is_empty() or home == Rooms.START: return
	for file in records:
		file.handover_room = home

# Everything except the independent common media.
static func _supplied_stock(bins:Array, gates:Dictionary, debug_card:=false, lucky:=false, initial_alert:=0, hardcore:=false,rules=Catalog)->void:
	var shuffled:=_base_stock(bins,gates,debug_card,lucky,initial_alert,hardcore,rules)
	for i in floori(shuffled.size()/float(BINS_PER_EXTRA_SUPPLY)):
		var target:Fixture=shuffled.pick_random()
		var rarity:=roll_rarity(target.tier,randi_range(0,9999)/100.0,lucky,0,hardcore,Terms.danger+Terms.alert_points(initial_alert),rules)
		target.loot.append(_reward(target.room,rarity,randi_range(rules.MEDIA_END,99),rules))

# Everything except the extra supplies. Returns the ordinary boxes in stocking order.
static func _base_stock(bins:Array, gates:Dictionary, debug_card:=false, lucky:=false, initial_alert:=0, hardcore:=false,rules=Catalog)->Array:
	var ordinary:=bins.filter(func(box):return box.passcode.is_empty())
	var stock:=_fill_boxes(ordinary,gates,debug_card,lucky,initial_alert,hardcore,rules)
	var shuffled:Array=stock.bins
	var candidates:=shuffled.duplicate()
	for i in 4:
		var remote:=Remote.new(i==0)
		if candidates.is_empty(): candidates=shuffled.duplicate()
		var box:=_weighted_box(candidates,remote.rarity,rules)
		box.loot.append(remote)
		candidates.erase(box)
	for box:Fixture in bins:
		if box.passcode.is_empty():continue
		for i in (2 if initial_alert>=90 else 1):
			var roll:=_room_roll(box,i,randi_range(0,99),rules)
			box.loot.append(_box_reward(box.room,Item.Rarity.RARE,roll,stock.relics,rules))
	if not shuffled.is_empty():
		# Separate rolls keep the quota independent of rarity and preserve progression items.
		var available:=shuffled.duplicate()
		for i in mini(available.size(),randi_range(1,2)):
			var target:=_weighted_box(available,Item.Rarity.UNCOMMON,rules)
			target.loot.append(Catalog.make(&"garter"))
			available.erase(target)
	return shuffled

static func _fill_boxes(bins:Array,gates:Dictionary,debug_card:bool,lucky:=false,initial_alert:=0,hardcore:=false,rules=Catalog)->Dictionary:
	var relics:={}
	var shuffled:=bins.duplicate()
	shuffled.shuffle()
	# Luck needs half points even at zero danger. Preserve the whole-percent stream for legacy saves.
	var precise := initial_alert>0 or Terms.danger>0 or (lucky and rules==Catalog)
	for box:Fixture in shuffled:
		var count:=2 if randf()<0.6 else 1
		for i in count:
			var roll:=randi_range(0,9999)/100.0 if precise else float(randi_range(0,99))
			var category:=_room_roll(box,i,randi_range(0,99),rules)
			var rarity:=roll_rarity(box.tier,roll,lucky,initial_alert if category<rules.MEDIA_END else 0,hardcore,Terms.danger+Terms.alert_points(initial_alert),rules)
			box.loot.append(_box_reward(box.room,rarity,category,relics,rules))
	# Preserve the key chain independently of slot rolls, even in a run with no rares.
	var blocked:Array=gates.keys()+(Rooms.with("no_card") if rules == Catalog else rules.NO_CARD)
	for room:String in gates:
		if room==Rooms.GATE:
			if not debug_card: exit_safe(bins).loot.push_front(Catalog.access_card(room,gates[room]))
		else:
			place(shuffled,Catalog.access_card(room,gates[room]),[],blocked)
	place_keys(shuffled,gates)
	return {"relics":relics,"bins":shuffled}

static func _weighted_box(bins:Array,rarity:Item.Rarity,rules=Catalog)->Fixture:
	return Draw.proportional(bins,bins.map(func(box):return rules.PLACEMENT_WEIGHTS[box.tier-1][rarity-1]))

static func _restock_weight(item:Item, room:String)->float:
	if item.recording_id:
		var weights:Vector3i=ROOM_STOCK.get(room,Vector3i(Catalog.VIDEO_END,Catalog.MEDIA_END-Catalog.VIDEO_END,0))
		return weights.x/float(Catalog.VIDEO_END)
	if item.stock_rooms.is_empty():return 1.0
	return 12.0 if room in item.stock_rooms else 0.25

# Reserve real copies before distributing the rest. Never duplicate protected stacks.
static func _reserve_media(bins:Array, items:Array, keep:Dictionary)->Dictionary:
	var reserved:={}
	for box:Fixture in bins:
		var archive:=box.room==Rooms.ARCHIVE
		if not archive and not (box.room==Rooms.MONITOR and box.kind=="safe"):continue
		var best:Item
		for item:Item in items:
			if keep.has(item) or reserved.has(item):continue
			if not (item.document_id if archive else item.recording_id):continue
			if not best or absi(item.rarity-box.tier)<absi(best.rarity-box.tier):best=item
		if best:reserved[best]=box
	return reserved

# Room credentials stay where they were left. Each other item has one owner,
# even when a stack member belongs to both the initial stock and a carried stack.
static func redistribute(stock:Dictionary, loose:Array, retained:Array, rng:RandomNumberGenerator)->void:
	var keep:Dictionary={}
	for item:Item in retained:
		if not item:continue
		keep[item]=true
		for file in item.stack_members:keep[file]=true
	var bins:=stock.keys().filter(func(box):return box.passcode.is_empty())
	var pool:Dictionary={}
	for box:Fixture in stock:
		# Only the original stock is replenished.
		for item:Item in stock[box]:
			if not keep.has(item):
				item.uses_spent=0
				if item.supply_id == &"energy_pouch": item.opened = false
		for item:Item in stock[box]+box.loot:
			if not item.is_room_key():pool[item]=true
		box.loot=box.loot.filter(func(item):return item.is_room_key())
	for item:Item in loose:
		if not item.is_room_key():pool[item]=true
	# Enemy drops inside a key stack may have no original stock entry.
	for item:Item in pool.keys():
		if item.use_method==Item.Binding.Method.KEY:
			for key in item.stack_members:pool[key]=true
	var items:=pool.keys()
	# Reserve the vault stock before rolling ordinary bins. Protected copies stay with their owner.
	var reserved:={}
	for box:Fixture in stock:
		if box.passcode.is_empty():continue
		for original:Item in stock[box]:
			if not keep.has(original):reserved[original]=box
	for box:Fixture in stock:
		if box.passcode.is_empty():continue
		for original:Item in stock[box]:
			if not keep.has(original):continue
			for other:Item in items:
				if other.rarity==Item.Rarity.RARE and not keep.has(other) and not reserved.has(other):
					reserved[other]=box
					break
	reserved.merge(_reserve_media(bins,items,keep.merged(reserved)))
	var starter:=false
	for i in range(items.size()-1,-1,-1):
		var j:=rng.randi_range(0,i)
		var item:Item=items[j]
		items[j]=items[i]
		if keep.has(item):continue
		item.stack_members.clear()
		item.quantity=1
		item.height=Item.Height.LOW
		if reserved.has(item):
			reserved[item].loot.append(item)
			continue
		# Keep an escape tool accessible after the cell is locked again.
		var wire:=not starter and item.supply_id==&"wire"
		var safe_key:=String(item.key_for).begins_with("safe_")
		var open:=bins.filter(func(box):
			if wire and (box.room!=Rooms.START or box.kind=="safe"):return false
			return not (safe_key and box.kind=="safe"))
		var weights:=open.map(func(box):
			var affinity:float=[8.0,2.0,1.0][absi(box.tier-item.rarity)]
			return _restock_weight(item,box.room)*affinity/pow(1.0+box.loot.size(),2))
		var chosen:Fixture=Draw.running(open,weights,rng)
		chosen.loot.append(item)
		starter=starter or wire

static func room_lock_id(room:String)->StringName:
	return StringName("room_"+room)

static func place_keys(bins:Array,gates:Dictionary)->void:
	var open_bins:Array=[]
	var next_rooms:Array[String]=[]
	var accessible:Array[String]=[Rooms.START]
	for bin:Fixture in bins:
		if bin.kind!="safe":
			open_bins.append(bin)
		if bin.room!=Rooms.START and not gates.has(bin.room) and bin.room not in next_rooms:
			next_rooms.append(bin.room)
	next_rooms.shuffle()
	for bin:Fixture in open_bins:
		if bin.room==Rooms.START:
			bin.loot.push_front(Catalog.make(&"wire"))
			break
	for room:String in next_rooms:
		place(open_bins,Catalog.key_for(room,room_lock_id(room)),accessible)
		accessible.append(room)
	place(open_bins,Catalog.key_for(Rooms.START,room_lock_id(Rooms.START)),accessible,[Rooms.START])
	for bin:Fixture in bins:
		if bin.kind=="safe":
			place(open_bins,Catalog.key_for(bin.safe_label(),bin.door.lock_kind),accessible,[bin.room])
