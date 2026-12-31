extends SceneTree

const Loot := preload("res://factory_loot.gd")
const Item := Loot.Item
const Style := preload("res://factory/interface_finish.gd")
const Progress := preload("res://player/escape_progress.gd")
const Inventory := Progress.Inventory
const Slots := preload("res://factory/save_slots.gd")
const Catalog := preload("res://factory/guide_catalog.gd")
const ItemCatalog := preload("res://items/catalog.gd")
const Skills := preload("res://player/skills.gd")
const Vaults := preload("res://factory/vaults.gd")
const Remote := preload("res://items/remote.gd")
const State := preload("res://factory/run_state.gd")
var failures := 0
var costs := 0

# A script error ends its function early and reads as a pass, so count them.
class Faults extends Logger:
	var count := 0
	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_SCRIPT: count += 1
var faults := Faults.new()

func _initialize() -> void:
	run.call_deferred()

func check(ok:bool, label:String) -> void:
	if ok: return
	failures += 1
	if failures<8: push_error("Loot: "+label)

func key_stacks() -> void:
	var bag := Inventory.new()
	var left := Inventory.Slot.LEFT_HAND
	var right := Inventory.Slot.RIGHT_HAND
	var low := Item.Height.LOW
	var rooms := ItemCatalog.key_for("A",&"room_A")
	check(bag.receive(rooms,left,low) and bag.receive(ItemCatalog.key_for("B",&"room_B"),left,low),"stack distinct room keys")
	check(rooms.opens_lock(&"room_A") and rooms.opens_lock(&"room_B") and not rooms.opens_lock(&"room_C"),"match individual room codes")
	bag.use_held(left)
	check(rooms.quantity==2 and rooms.stack_name()=="房间钥匙" and rooms.stack_summary()=="A钥匙、B钥匙","reusable key list")
	var safe := ItemCatalog.key_for("S",&"safe_S")
	check(not Inventory.can_stack(rooms,safe) and not Inventory.can_stack(rooms,ItemCatalog.make(&"binding_key")),"separate key groups")
	var cards := Inventory.new()
	var pin := Vaults.card("监控室", 34)
	var access := ItemCatalog.access_card("A",&"access_A")
	var other := Vaults.card("档案室", 34)
	var exit := ItemCatalog.access_card("B",&"access_B")
	for card in [pin, access, other, exit]:
		check(cards.receive(card,left,low),"mixed card pickup")
	check(pin.quantity==4 and not cards.receive(ItemCatalog.access_card("C",&"access_C"),left,low),"card cap")
	check(not Inventory.can_stack(rooms,access) and not pin.opens_lock(other.key_for),"no card/key merge or PIN bypass")
	check(pin.stack_summary().contains(other.inspection_note) and pin.stack_summary().contains(pin.inspection_note),"both PINs visible")
	check(Progress.Cargo.new(cards,exit.key_for).held_card,"exit card behind PIN")
	var returned := cards.recall_vault_cards()
	check(returned.get(pin.key_for)==pin and returned.get(other.key_for)==other and pin.quantity==1,"recall original PINs")
	check(cards.item_at(left)==access and access.quantity==2 and access.opens_lock(exit.key_for),"remaining access cards")
	check(bag.receive(safe,right,low) and bag.receive(ItemCatalog.key_for("T",&"safe_T"),right,low) and safe.opens_lock(&"safe_T"),"safe key stack")
	for master in [false,true]:
		bag = Inventory.new()
		var create := ItemCatalog.make.bind(&"master_key") if master else ItemCatalog.make.bind(&"binding_key")
		for i in 6:
			check(bag.receive(create.call(),left,low),"receive key %d" % i)
		var stack := bag.item_at(left)
		var extra: Item = create.call()
		check(stack.quantity==6 and not bag.receive(extra,left,low) and bag.receive(extra,right,low),"seventh key requires another slot")
		check(not Inventory.can_stack(extra,ItemCatalog.make(&"binding_key") if master else ItemCatalog.make(&"master_key")),"master key separate")
		for remaining in range(5,0,-1):
			bag.use_held(left)
			check(stack.quantity==remaining and stack.stack_members.size()==remaining-1 and stack.usable(),"consume one key")
		bag.use_held(left)
		check(not bag.item_at(left) and bag.item_at(right)==extra,"remove spent key stack only")
	bag = Inventory.new()
	var drop := ItemCatalog.make(&"binding_key")
	check(bag.receive(drop,left,low) and bag.receive(ItemCatalog.make(&"binding_key"),left,low),"dropped pair")
	var box := Loot.Fixture.new()
	Loot.redistribute({box:[]},[drop],[],RandomNumberGenerator.new())
	check(box.loot.size()==2 and drop.quantity==1,"custody preserves both enemy drops")
	box.free()

func inventory() -> void:
	var bag := Inventory.new()
	var slot := Inventory.Slot.LEFT_HAND
	var low := Item.Height.LOW
	var tape := ItemCatalog.recording(&"kick",2)
	check(bag.receive(tape,slot,low),"receive recording")
	check(bag.receive(ItemCatalog.recording(&"punch",2),slot,low),"same rarity, different skill")
	check(not bag.receive(ItemCatalog.recording(&"kick",1),slot,low),"other level")
	check(not bag.receive(ItemCatalog.make(ItemCatalog.ids("paper")[2]),slot,low),"document in recording stack")
	check(tape.quantity==2 and tape.stack_members.size()==1 and tape.documents().is_empty(),"recording identity")
	check(tape.stack_name()=="录像带" and tape.stack_summary().split("\n").size()==2,"mixed recording label")
	var pair := ItemCatalog.recording(&"punch",2)
	bag._merge_stack(pair,ItemCatalog.recording(&"kick",2))
	check(not bag.receive(pair,slot,low) and tape.quantity==2 and pair.quantity==2,"two pairs cannot merge")
	bag.move_pocket_item(slot,Inventory.Slot.size(),low)
	bag.pocket_used.connect(func():costs+=1)
	bag.can_access_pocket = func(cost): return cost==0
	check(bag.receive(ItemCatalog.recording(&"kick",2),slot,low,low,5) and costs==0 and tape.quantity==2,"no mana fallback")
	check(bag.receive(ItemCatalog.recording(&"kick",2),slot,low) and costs==1 and tape.quantity==3,"pocket stacking")
	check(tape.stack_summary().contains("×2") and tape.stack_members.size()==2,"repeated skill count")
	check(bag.receive(pair,slot,low) and costs==1 and bag.item_at(slot).quantity==3,"full pocket skipped")
	check(not bag.receive(ItemCatalog.recording(&"kick",2),slot,low) and costs==1,"fourth tape rejected")
	for tier in range(1,4):
		var trial := Inventory.new()
		var ids: Array = [Skills.COMMON,Skills.UNCOMMON,Skills.RARE][tier-1]
		for i in 3: check(trial.receive(ItemCatalog.recording(ids[i],tier),slot,low),"mixed tapes at grade %d" % tier)
		var fourth := ItemCatalog.recording(ids[0],tier)
		check(not trial.receive(fourth,slot,low) and trial.receive(fourth,Inventory.Slot.RIGHT_HAND,low),"fourth tape needs a free slot")
		var rewards := Progress.Cargo.new(trial,&"exit")
		check(rewards.recordings=={ids[0]:2,ids[1]:1,ids[2]:1} and rewards.score==0,"individual recording rewards")
	var other := Inventory.Slot.RIGHT_HAND
	for i in [0,2,4]:
		check(bag.receive(ItemCatalog.make(ItemCatalog.ids("paper")[i]),other,low),"mixed documents")
	var cargo := Progress.Cargo.new(bag,&"access_基地大门")
	check(cargo.tiers==[1,1,1] and cargo.score==6 and cargo.count==3,"only files pay")
	var categories := {}
	for row in Catalog.entries(Catalog.Page.ITEMS):
		categories[row.item.category()] = true
		check(row.facts.has("稀有度"),"rarity in guide")
	check(categories.size()==4,"catalog categories")
	for tier in range(1,4):
		var counts := [0,0,0]
		for roll in 100: counts[Loot.roll_rarity(tier,roll)-1]+=1
		check(counts==ItemCatalog.ODDS[tier-1],"odds boundaries")
		var lucky := [0,0,0]
		for roll in 10000: lucky[Loot.roll_rarity(tier,roll/100.0,true)-1]+=1
		check(lucky==[counts[0]*100-250,counts[1]*100-250,counts[2]*100+500],"lucky odds boundaries")

		for alert in [0,1,25,40,50,100]:
			for luck in [false,true]:
				var outcomes := [0,0,0]
				for roll in 10000:
					outcomes[Loot.roll_rarity(tier,roll/100.0,luck,alert)-1]+=1
				var boosted_u := mini(4000,100*counts[1]+4*alert)
				var boosted_r: int = 100*counts[2]+2*alert
				var share := 250 if luck else 0
				check(outcomes==[10000-boosted_u-boosted_r-share,boosted_u-share,boosted_r+2*share],"media and luck stack at zero danger")
				var hard_outcomes := [0,0,0]
				for roll in 10000:
					hard_outcomes[Loot.roll_rarity(tier,roll/100.0,luck,alert,true)-1]+=1
				var rare := roundi((boosted_r*3+[2800,4000,5000][tier-1]*2)/5.0)
				var uncommon := roundi((boosted_u*3+4000*2)/5.0)
				check(hard_outcomes==[10000-rare-uncommon-share,uncommon-share,rare+2*share],"hardcore leaves luck intact after eight quality steps")

func check_stock(box) -> void:
	check(Loot.ROOM_STOCK.has(box.room),"missing room profile "+box.room)
	if box.room=="档案室":
		check(box.loot.any(func(it):return it.document_id!=&""),"archive without paperwork")
	if box.room=="监控室" and box.kind=="safe":
		check(box.loot.any(func(it):return it.recording_id!=&""),"monitor safe without a tape")

func presentation() -> void:
	var seen := {}
	var list := ItemList.new()
	for grade in range(1,4):
		var skill = [Skills.COMMON,Skills.UNCOMMON,Skills.RARE][grade-1][0]
		var tape := ItemCatalog.recording(skill,1)
		var file := ItemCatalog.make(ItemCatalog.ids("paper")[2*(grade-1)])
		for item: Item in [tape,file]:
			check(item.rarity==grade and item.icon and not seen.has(item.icon),"distinct document and recording art per grade")
			seen[item.icon]=true
			var row := list.add_item(item.display_name,item.icon)
			Style.quality_list(list,row,grade)
			check(list.get_item_custom_fg_color(row)==Style.QualityInk[grade],"item list ink")
			for compact in [true,false]:
				var line := preload("res://container_contents.gd").item_row(item.display_name,item.icon,grade,compact)
				check(line.get_child(1).get_theme_color("font_color")==Style.QualityInk[grade],"matching box and survey colors")
				line.free()
	list.free()
	for pair in [[1,6],[2,7],[3,5]]:
		check(ItemCatalog.make(ItemCatalog.ids("tool")[pair[0]]).icon!=ItemCatalog.make(ItemCatalog.ids("tool")[pair[1]]).icon,"distinct tool variants")
	var stack := ItemCatalog.make(ItemCatalog.ids("paper")[0])
	var rare := ItemCatalog.make(ItemCatalog.ids("paper")[4])
	stack.stack_members.append(rare)
	check(Style.stack_face(stack)==rare and stack.rarity==Item.Rarity.COMMON,"show top grade without changing score")
	stack.stack_members.clear()
	check(Style.stack_face(stack)==stack,"restore ordinary cover after split")

func themes() -> void:
	var spring := ItemCatalog.supply(&"spring")
	check(spring.rarity==Item.Rarity.UNCOMMON and spring.use_method==Item.Binding.Method.PICK and spring.maximum_uses==4 and spring.use_time_factor==3.0,"uncommon lockpick spring")
	check(spring.icon!=ItemCatalog.template(&"wire").icon and spring.inspect_model!=ItemCatalog.template(&"wire").inspect_model,"spring has unique art")
	var found := false
	seed(177)
	# Rooms come from the table, so moving the spring to another parts store keeps this green.
	for room: String in ItemCatalog.rooms_of(&"spring"):
		for i in 100: found = found or Loot._reward(room,Item.Rarity.UNCOMMON,99).supply_id==&"spring"
	check(found,"spring in a room that lists it")
	for id in ItemCatalog.ids("paper"):
		check(ItemCatalog.make(id).inspect_model!=null,"file model "+id)
	for room in Loot.ROOM_STOCK:
		for tier in [1,2,3]:
			if Loot.ROOM_STOCK[room].y:
				var paper := Loot._reward(room,tier,ItemCatalog.VIDEO_END)
				check(paper.tier==tier and room in paper.stock_rooms,"local document "+room+str(tier))
			var tool := Loot._reward(room,tier,99)
			check(tool.tier==tier and room in tool.stock_rooms,"local tool "+room+str(tier))
	var box := Loot.Fixture.new()
	box.room="档案室"
	var first := ItemCatalog.make(ItemCatalog.ids("paper")[0])
	var second := ItemCatalog.make(ItemCatalog.ids("paper")[2])
	first.stack_members.append(second)
	first.quantity=2
	Loot.redistribute({box:[first,second]},[],[first],RandomNumberGenerator.new())
	check(box.loot.is_empty() and first.quantity==2 and first.stack_members==[second],"no duplicate archive stack on reset")
	box.room="旧工具间"
	box.kind="toolbox"
	var safe := Loot.Fixture.new()
	safe.room=box.room
	safe.kind="safe"
	var wire := ItemCatalog.supply(&"wire")
	var picks := ItemCatalog.supply(&"picks")
	var rng := RandomNumberGenerator.new()
	rng.seed=37
	for i in 12:
		wire.use_once()
		Loot.redistribute({box:[wire],safe:[picks]},[],[],rng)
		check(box.loot.has(wire) and wire.remaining_uses==2,"custody restores starter wire outside safe")
	safe.free()
	box.free()

func check_lucky_precision(bins: Array, gates: Dictionary) -> void:
	# Danger 0 and 1 share a step. Both must roll the same half-point odds with luck.
	var rolls := []
	for selection in [{},{"weak":1}]:
		Loot.Terms.install(selection)
		seed(42)
		for box in bins: box.loot.clear()
		Loot._fill_boxes(bins,gates,false,true)
		rolls.append(bins.map(func(box): return box.loot.map(func(item): return item.rarity)))
	Loot.Terms.install()
	check(rolls[0]==rolls[1],"lucky zero-danger stock uses the same precision as the rest of the step")

func sweep(stage) -> void:
	var expected := {}
	for id in Skills.COMMON: expected[id] = Item.Rarity.COMMON
	for id in Skills.UNCOMMON: expected[id] = Item.Rarity.UNCOMMON
	for id in Skills.RARE: expected[id] = Item.Rarity.RARE
	check(expected.size()==ItemCatalog.RECORDINGS.size() and expected.has_all(ItemCatalog.RECORDINGS.keys()),"all skills assigned a recording rarity")
	var totals := [[0,0,0],[0,0,0],[0,0,0]]
	var empty_archives := 0
	var videos := {}
	var required := {}
	for gate in stage.new_doors:
		required[gate.access_code if "access_code" in gate else gate.lock_kind] = true
	var ordinary: Array = stage.containers.filter(func(box): return box.passcode.is_empty())
	check_lucky_precision(ordinary,stage.card_rooms)
	for box in ordinary:
		if box.kind=="safe": required[box.door.lock_kind] = true
	for i in 500:
		seed(i)
		for box in stage.containers: box.loot.clear()
		# Replay the same rolls before the four fixed devices, garters and extra supplies.
		Loot._fill_boxes(ordinary,stage.card_rooms,false)
		var lengths := {}
		for box in ordinary:
			lengths[box]=box.loot.size()
			check_stock(box)
			box.loot.clear()
		seed(i)
		Loot.populate(stage.containers,stage.card_rooms)
		var safe := Loot.exit_safe(stage.containers)
		if not stage.containers.any(func(box):return box.room=="档案室" and box.loot.any(func(it):return it.document_id!=&"")):
			empty_archives+=1
		var devices := [0,0,0]
		for box in ordinary:
			var seen := false
			for extra in box.loot.slice(lengths[box]):
				if extra is Remote:
					check(not seen,"remote boxes must differ")
					seen=true
					devices[extra.rarity-1]+=1
			box.loot.resize(lengths[box])
		check(devices==[3,0,1],"remote count")
		var keys := {}
		# A random wire is identical to the guaranteed one. Only discount a leading
		# wire from a box with at least one other reward, preferring a three-item box.
		var start: Item
		var largest := 1
		for box in ordinary:
			if box.room!="旧工具间" or box.kind=="safe": continue
			var head: Item = box.loot.front()
			if head.supply_id!=&"wire": continue
			var size: int = box.loot.filter(func(it): return not required.has(it.key_for)).size()
			if size>largest:
				start = head
				largest = size
		for box in ordinary:
			var rewards := 0
			for item: Item in box.loot:
				if item.is_room_key() or String(item.key_for).begins_with("safe_"):
					check(not keys.has(item.key_for),"duplicate credential")
					keys[item.key_for] = true
					check(item.key_for!=Loot.room_lock_id(box.room) and item.key_for!=stage.card_rooms.get(box.room),"self key")
					if item.key_for==stage.exit_gate.access_code: check(box==safe,"exit safe")
					elif String(item.key_for).begins_with("safe_"):
						check(box.kind!="safe" and not String(item.key_for).begins_with("safe_"+box.room+"_"),"safe loop")
					continue
				if item==start: continue
				rewards += 1
				totals[box.tier-1][item.rarity-1] += 1
				if item.recording_id:
					check(expected.get(item.recording_id)==item.rarity,"recording ID and rarity")
					videos[item.recording_id] = true
			check(rewards in [1,2],"random slots %s %d roll %d" % [box.room,rewards,i])
		check(start and keys.size()==required.size() and keys.has_all(required.keys()),"required items")
	check(videos.has_all(expected.keys()),"all recordings")
	for i in 3:
		var count:int=totals[i][0]+totals[i][1]+totals[i][2]
		if count==0: continue
		for j in 3:
			var p:float=ItemCatalog.ODDS[i][j]/100.0
			check(absf(totals[i][j]-count*p)<6*sqrt(count*p*(1-p)),"sample distribution")
	print("500 rolls on ",ordinary.size()," containers: ",totals," empty archives: ",empty_archives)

# 收押后补货偏本房：房间表收了它的房间权重 12，别处 0.25。
func restock() -> void:
	var rooms = JSON.parse_string(FileAccess.get_file_as_string("res://factory/rooms.json"))
	var wrong: Array[String] = []
	var pairs := 0
	for kind in [["tool", "tools"], ["paper", "papers"]]:
		for id: StringName in ItemCatalog.ids(kind[0]):
			var item: Item = ItemCatalog.make(id)
			for room: String in rooms:
				if not rooms[room] is Dictionary or not rooms[room].has("stock"): continue
				var wanted: float = 12.0 if rooms[room].get(kind[1], []).has(String(id)) else 0.25
				pairs += 1
				if Loot._restock_weight(item, room) != wanted: wrong.append("%s@%s" % [id, room])
	check(pairs > 0 and wrong.is_empty(), "本房补货权重应为 12、别处 0.25，不符 %d 处：%s" % [wrong.size(), ", ".join(wrong.slice(0, 8))])

func run() -> void:
	OS.add_logger(faults)
	key_stacks()
	inventory()
	presentation()
	themes()
	restock()
	var play: String = ProjectSettings.get_setting_with_override("application/run/play_scene")
	var stage = load(play).instantiate()
	stage.get_node("Player").build.points=Vector3i(4,3,5)
	seed(893)
	root.add_child(stage)
	current_scene = stage
	await physics_frame
	var bag = stage.player.inventory
	var tape := ItemCatalog.recording(&"kick",2)
	bag.pockets[0] = tape
	bag._merge_stack(tape,ItemCatalog.recording(&"kick",2))
	bag._merge_stack(tape,ItemCatalog.recording(&"punch",2))
	var sensed = stage.perception._summarize([tape,ItemCatalog.recording(&"kick",3)])
	check(sensed.items.size()==3 and sensed.items[0].count==2,"sensed recording groups")
	var row = preload("res://container_contents.gd").item_row(tape.inventory_label(),tape.icon,tape.rarity)
	check(row.get_child(-1).text=="罕见","recording badge")
	row.free()
	var codes := []
	for box in stage.containers:
		for key in box.loot.duplicate():
			if not String(key.key_for).begins_with("room_") or codes.size()>=6: continue
			check(bag.receive(key,Inventory.Slot.LEFT_HAND,Item.Height.LOW),"pick up room key")
			codes.append(key.key_for)
			box.loot.erase(key)
	check(codes.size()>=2,"multiple room keys in layout")
	bag.move_pocket_item(Inventory.Slot.LEFT_HAND,Inventory.Slot.size()+1,Item.Height.LOW)
	var data := State.capture(stage)
	data.erase("initial_alert") # Older runs have no bonus.
	check(Slots.load_run(self,bytes_to_var(var_to_bytes(data))),"load")
	await scene_changed
	await physics_frame
	stage = current_scene
	check(not has_meta(&"load_error"),"load without initial alert")
	var copy: Item = stage.player.inventory.pockets[0]
	check(copy.icon==ItemCatalog.Tapes[1],"tape cover after load")
	check(copy.recording_id==&"kick" and copy.tier==2 and copy.quantity==3 and copy.stack_members[0].recording_id==copy.recording_id and copy.stack_members[1].recording_id==&"punch","tape load")
	stage.reset_after_custody()
	var keys: Item = stage.player.inventory.pockets[1]
	check(keys and keys.quantity==codes.size() and codes.all(keys.opens_lock),"room keys after load and custody")
	check(copy.quantity==3 and stage.player.inventory.pockets[0]==copy,"custody retains recording stack")
	for box in stage.containers:
		check_stock(box)
		check(not box.loot.has(copy) and not copy.stack_members.any(func(member):return box.loot.has(member)),"no duplicated recording")
	sweep(stage)
	unload_current_scene()
	await process_frame
	await create_timer(0.6).timeout
	OS.remove_logger(faults)
	check(faults.count == 0, "%d 处脚本错误（检查没跑到）" % faults.count)
	print("RARITY failures ",failures)
	quit(int(failures>0))
