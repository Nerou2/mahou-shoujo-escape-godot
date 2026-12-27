extends RefCounted

const Mode := preload("res://modpanel/availability.gd")
const Ground := preload("res://factory/ground_pickup.gd")
const Crevice := preload("res://factory/wall_crevice.gd")
const Stool := preload("res://pixel_top/stool.gd")
const Access := preload("res://factory/access_door.gd")
const Patrol := preload("res://factory/patrol.gd")
const VentMarks := preload("res://modpanel/vent_marks.gd")
const Hook := preload("res://pixel_top/thin_hook.gd")
const Furnishing := preload("res://pixel_top/furnishing.gd")
const Fixture := preload("res://search_fixture.gd")
const Item := preload("res://items/item.gd")
const Traps := preload("res://factory/floor_traps.gd")
const Terms := preload("res://factory/terms.gd")
const LABELS := {"player":"自己","enemy":"敌人","item":"物品","door":"房门","box":"箱柜","vent":"管道","interact":"交互物"}
const COLORS := {"player":Color("#80f3bf"),"enemy":Color("#ff8192"),"item":Color("#ffda74"),
	"door":Color("#ffc394"),"box":Color("#c2adff"),"vent":Color("#82eeff"),"interact":Color("#8cc7ff")}
const ROOMS := [Color("#364e65"),Color("#405464"),Color("#345663"),Color("#484e69"),
	Color("#395657"),Color("#4d4c62"),Color("#454f60"),Color("#335068")]

var rows: Array[Dictionary] = []
var by_id := {}
var rooms: Array[Dictionary] = []
var stage
var floor_node
var encounter
var serial := {}

static func scan(world) -> Dictionary:
	var catalog := new()
	if Mode.allows_tools() and _valid(world) and world.is_node_ready() and world.has_node("PatrolEncounter") and world.has_node("Floor") and world.get("new_doors") != null:
		catalog._collect(world)
	return {"rows":catalog.rows,"by_id":catalog.by_id,"rooms":catalog.rooms}

static func _valid(obj) -> bool:
	return is_instance_valid(obj) and not obj.is_queued_for_deletion()

func _collect(world) -> void:
	stage = world
	floor_node = stage.get_node("Floor")
	encounter = stage.get_node("PatrolEncounter")
	var palette := {}
	for patch in floor_node.patches:
		if not palette.has(patch.name):
			palette[patch.name] = Color("#263a4f") if patch.name in ["环廊","出口","东侧出口"] else ROOMS[palette.size() % ROOMS.size()]
		rooms.append({"name":patch.name, "bounds":Rect2(patch.area).abs(), "color":palette[patch.name]})
	_actors()
	_storage()
	_vents()
	_fixtures()
	_hazards()
	for row in rows:
		row.search = "%s %s %s %s %s %s %.1f %.1f" % [LABELS[row.category],row.name,row.facility,row.state,row.detail,row.room,row.pos.x,row.pos.y]

func _row(category: String, obj, pos: Vector2, name: String, state: String, detail: String, kind: String,
		index := -1, room := "", code := "active", key := "") -> Dictionary:
	if index < 0: index = serial.get(kind,0)
	serial[kind] = index + 1
	if key.is_empty(): key = category + ":" + str(obj.get_instance_id())
	if room.is_empty(): room = floor_node.location_at(pos)
	if room.is_empty(): room = "区域边界"
	var facility := name if category=="interact" else ""
	if category not in ["player","vent"]: name += " #" + str(index + 1)
	var row := {"id":key,"category":category,"ref":obj,"pos":pos,"room":room,"name":name,"state":state,"detail":detail,
		"index":index,"kind":kind,"color":COLORS[category],"code":code,"facility":facility,
		"bounds":Rect2(),"path":PackedVector2Array(),"other_id":"","ground":false,"settled":false,"item":null,"height":0,"number":0}
	rows.append(row)
	by_id[key] = row
	return row

func _list(items: Array) -> String:
	var names := PackedStringArray()
	for item in items:
		if item: names.append(item.inventory_label())
	return "、".join(names) if not names.is_empty() else "无"

func _items(items: Array, owner, pos: Vector2, source: String, kind: String, room := "") -> void:
	for item in items:
		if not item: continue
		var key := "item:" + str(item.get_instance_id())
		if by_id.has(key): continue
		var info := PackedStringArray([item.category_label() + " · " + item.rarity_label()])
		if item.maximum_uses > 0:
			info.append("剩余使用次数 " + item.wear_label())
		if item.mixed_stack(): info.append(_list(item.stack_items()))
		if item.inspection_note: info.append(item.inspection_note)
		var row := _row("item",owner,pos,item.inventory_label(),source,"\n".join(info),kind,serial.get("goods",0),room,"active",key)
		serial.goods = row.index + 1
		row.item = item
		row.ground = owner is Ground
		row.settled = row.ground and owner.settled
		row.height = item.height

func _actors() -> void:
	var p = stage.player
	var pose: String = ["站立","坐姿","躺姿","蹲姿"][p.posture]
	if p.being_escorted: pose += " · 押送中"
	var stats := "体力 %.1f / %.1f\n魔力 %.1f / %.1f\n警戒值 %d" % [p.stamina,p.stamina_limit,p.mana,p.mana_limit,encounter.alert.value]
	_row("player",p,p.global_position,"自己",pose,stats,"player")
	for i in encounter.enemies.size():
		var unit = encounter.enemies[i]
		if not _valid(unit) or unit.defeated_hidden(): continue
		var fixed: bool = unit.kind == Patrol.Kind.TURRET
		var desc: String = unit.description()
		var state := desc.get_slice("\n",0)
		if unit.reinforcement: state = "增援 · " + state
		if unit.mod_stationary(): state += " · 禁止移动"
		var info := desc.substr(desc.find("\n")+1)
		if fixed: info += "\n弹药 %d / %d" % [unit.stock,unit.stock_limit]
		info += "\n携带 %d 件 · %s" % [unit.cargo.size(),_list(unit.cargo)]
		var row := _row("enemy",unit,unit.global_position,unit.title,state,info,"turret" if fixed else "enemy",i,"","active" if unit.health>0 else "spent")
		_items(unit.cargo,unit,row.pos,"敌人携带 · "+row.name,"cargo",row.room)
	for drop in stage.pickups:
		if not _valid(drop) or not drop.item or drop is Crevice: continue
		var source := ("地面" if drop.settled else "空中") if drop is Ground else "置物架"
		_items([drop.item],drop,drop.global_position,source,"ground" if drop is Ground else "shelf")

func _door_state(door) -> String:
	if door.breached: return "门板已损坏"
	if door is Access:
		if door.enemy_access: return "敌人通行中"
		if door._scanning: return "正在读卡"
		if door.free_passage and not door.opened: return "自动感应"
		return ["待刷卡","正在打开","等待通行","正在关闭"][door.phase]
	if door.opened: return "已打开"
	if door.has_lock: return "已上锁"
	if absf(door.get("slide") if "slide" in door else door.get("angle") if "angle" in door else 0.0)>0.001: return "部分开启"
	return "关闭未锁"

func _door_code(door) -> String:
	if door.breached: return "spent"
	if door.opened: return "open"
	return "locked" if door.has_lock or (door is Access and not door.free_passage) else "closed"

func _storage() -> void:
	var leaves := {}
	for i in stage.containers.size():
		var box = stage.containers[i]
		if not _valid(box) or not _valid(box.door): continue
		leaves[box.door] = true
		var status := _door_state(box.door) + (" · 已搜空" if box.searched else " · 未搜空")
		var info := "%d级 · %s · %s\n物品 %d 件 · %s" % [box.tier,"曾经打开" if box.opened_once else "从未打开",
			"已查看内容" if box.contents_seen else "内容未查看",box.loot.size(),_list(box.loot)]
		if box.kind=="safe":
			info += "\n" + ("已记录首开警戒" if encounter._opened_safes.has(box) else "未记录首开警戒")
		var row := _row("box",box,box.global_position,box.title(),status,info,box.kind,i,box.room,"empty" if box.searched else _door_code(box.door))
		row.bounds = box.survey_bounds().abs()
		_items(box.loot,box,row.pos,"位于箱柜 #"+str(i+1)+" · "+box.title(),"inside",box.room)
	for i in stage.openables.size():
		var door = stage.openables[i]
		if not _valid(door) or door in leaves: continue
		var title: String = stage.new_doors.get(door,stage.door_names.get(door,"房门"))
		if door == stage.cell_gate: title += " · 牢门"
		var area: String = door.get_meta(&"room","")
		var status := _door_state(door)
		var notes := PackedStringArray()
		if door in stage._pending_closures: notes.append("等待自动关闭")
		if stage.lines and stage.lines.locks.has(door): notes.append("临时封锁 %.1f 秒" % stage.lines.locks[door].left)
		if door is Access:
			notes.append("门禁 · " + str(door.get_meta(&"card_label","出口钥匙卡")))
			if door in stage.alarm_gates:
				var gate = stage.alarm_gates[door]
				notes.append("安检警报 · 不合格时警戒 +%d" % gate.penalty)
				if gate.cooldown > 0: notes.append("冷却 %.1f 秒 · %s" % [gate.cooldown,gate.failed_check])
				notes.append(gate.summary())
			for reader in [door.front,door.back]:
				if not _valid(reader): continue
				var reader_row := _row("interact",reader,reader.global_position,area+"读卡器",status,"控制 "+title,"reader",-1,area)
				reader_row.facility = "读卡器"
		else:
			notes.append("转门" if door.round_knob else "移门")
		var row := _row("door",door,door.global_position,title,status,"\n".join(notes),"access" if door is Access else "door",i,area,_door_code(door))
		row.bounds = door.survey_bounds().abs()
		var axis := Vector2.RIGHT.rotated(door.global_rotation) * 16.0
		row.path = PackedVector2Array([row.pos-axis,row.pos+axis])

func _vents() -> void:
	var numbers := {}
	for mark in VentMarks.entries(stage, true): numbers[mark.vent] = mark.id
	for i in stage.ducts.size():
		var vent = stage.ducts[i]
		if not _valid(vent) or not _valid(vent.other): continue
		var other = vent.other
		var number: int = numbers.get(vent,0)
		var title := "管道 %d" % number if number else "管道口"
		var status := "格栅已打开" if vent.opened else "格栅关闭 · 飞踢 %d / %d" % [vent.hits,vent.REQUIRED_KICKS]
		var info := "通往 %s（%.1f，%.1f）\n另一端格栅%s" % [other.room,other.global_position.x,other.global_position.y,"已打开" if other.opened else "关闭"]
		var row := _row("vent",vent,vent.global_position,title,status,info,"vent",i,vent.room,"open" if vent.opened else "closed")
		row.number = number
		row.other_id = "vent:" + str(other.get_instance_id())
		row.bounds = vent.survey_bounds().abs()
		var route := PackedVector2Array([vent.global_position])
		var pair := int(i) >> 1
		if pair < floor_node.active_plan.ducts.size():
			var points: Array = floor_node.active_plan.ducts[pair]
			for j in range(1,points.size()-1):
				var point: Array = points[j if i%2==0 else points.size()-1-j]
				route.append(floor_node.world(point[0],point[1]))
		route.append(other.global_position)
		row.path = route

func _fixtures() -> void:
	var bed = stage.bed
	var rest := _row("interact",bed,(bed.global_transform * bed.bounds).get_center(),"单人床","转移中" if bed.transferring else "休息设施","可用于休息。","bed")
	rest.bounds = (bed.global_transform * bed.bounds).abs()
	for prop in stage.scenery:
		if not _valid(prop) or prop is Hook or prop is Stool: continue
		if not (prop is Furnishing or prop is Fixture): continue
		var info: Array = stage.describe_fixture(prop,false)
		if info.size()<2: continue
		var fixture := _row("interact",prop,prop.global_position,info[0],"固定设施",info[1],prop.kind)
		fixture.bounds = prop.survey_bounds().abs()
	for seat in stage.stools:
		if not _valid(seat): continue
		var seated: bool = stage.player.seat==seat and stage.player.on_stool
		_row("interact",seat,seat.global_position,"凳子","正在使用" if seated else "空闲","坐下恢复体力 +50% · 可卡门","stool")
	for hook in stage.player.hook_sources:
		if not _valid(hook) or not hook is Hook: continue
		var height := str(Item.HEIGHT_NAMES.get(hook.mount_height,"?")) + "位"
		var status := height + " · " + ("已断裂" if hook.remaining<=0 else str(Hook.FINISH[hook.quality]))
		var info := "耐久 %.1f / %d" % [hook.remaining,Hook.CAPACITY[hook.quality]]
		var row := _row("interact",hook,hook.global_position,"细挂钩",status,info,"hook",-1,floor_node.location_at(hook.interaction_point()),"spent" if hook.remaining<=0 else "active")
		row.height = hook.mount_height
	for source in stage.mana_springs:
		if not _valid(source): continue
		var status := "剩余魔力 %.1f" % source.remaining if source.remaining>0 else "已耗尽"
		if stage.channel==source: status += " · 吸收中"
		var info := "容量 %d · 每秒吸收 %d" % [source.CAPACITIES[source.grade],source.ABSORPTION_RATE]
		var row := _row("interact",source,source.global_position,source.title(),status,info,"spring",-1,"","active" if source.remaining>0 else "empty")
		row.facility = "魔力漩涡"
		row.bounds = source.survey_bounds()
	for i in stage.crevices.size():
		var site = stage.crevices[i]
		if not _valid(site): continue
		var text := "已安装 · " + str(site.item.inventory_label()) if site.item else "空闲"
		var row := _row("interact",site,site.global_position,"墙缝",text,"高度 · "+Item.format_heights(site.height),"crevice",i)
		row.bounds = site.survey_bounds().abs()
		row.height = site.height
		_items([site.item],site,row.pos,"位于墙缝 #"+str(i+1),"crevice_item",row.room)

func _hazards() -> void:
	for arm in stage.capture_arms:
		if not _valid(arm): continue
		var state: String = ["待机","瞄准","伸出","抓取","收回","冷却","已损坏"][arm.phase]
		if arm.scanned: state += " · 已发现"
		var info := "等级 %d · 生命 %.1f / %.1f\n抓取范围 %.1f" % [arm.tier+1,arm.hp,arm.HP[arm.tier],arm.reach]
		_row("interact",arm,arm.global_position,"机械臂",state,info,"arm",-1,arm.room,"active" if arm.hp>0 else "spent")
	if stage.traps:
		var traps = stage.traps
		# 地板陷阱在踩中时才随机决定效果，查看时不得提前抽取。
		var effects := "触发时随机产生拘束、快感、淫纹、警报、高跟鞋或头部拘束效果。"
		if stage.player.has_motors(): effects += "也可能触发震动。"
		for cell in traps.plates:
			var spent: bool = traps.spent.has(cell)
			var status := "已触发" if spent else "待触发"
			if traps.rearm.has(cell): status += " · %.1f 秒后重置" % traps.rearm[cell]
			status += " · 已发现" if traps.revealed.has(cell) else " · 未发现"
			var pos := Vector2(cell)*Traps.GRID
			var row := _row("interact",traps,pos,"地板陷阱",status,effects,"plate",-1,"","spent" if spent else "active","plate:%d:%d:%d" % [traps.get_instance_id(),cell.x,cell.y])
			row.bounds = Rect2(pos,Vector2.ZERO).grow(Traps.HALF*(1.0+Terms.factor("plate_range")))
	if not stage.lines: return
	for device in stage.lines.devices:
		var infrared: bool = device.kind>0
		var status := "已失效" if device.spent else ("检测中" if stage.lines.active(device) else "间歇中")
		if device.cooldown>0: status = "冷却 %.1f 秒" % device.cooldown
		status = ["低位","低位","中位","高位"][device.kind]+" · "+status
		status += " · 已发现" if device.scanned else " · 未发现"
		var info := "绊倒角色并尝试限制腿部。坐、躺或跳跃可避开。"
		if infrared:
			var level: int = stage.lines.tier + 1
			info = "触发警报，警戒 +%d，附近门封锁 %d 秒。\n%s或隐身可避开。" % [4*level,5+5*level,["","跳跃","坐下、躺下","蹲下、坐下、躺下"][device.kind]]
		if Terms.rank("signal"): info += "\n触发后附近敌人会赶来。"
		var row := _row("interact",device,device.strip.get_center(),device.title,status,info,"infrared" if infrared else "line",-1,device.room,"spent" if device.spent else "active")
		row.bounds = device.strip.grow(2.0)
		row.path = PackedVector2Array([device.strip.position,device.strip.end])
		row.height = device.height
