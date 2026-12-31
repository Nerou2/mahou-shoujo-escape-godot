extends SceneTree

# Checks factory/rooms.json against the fixed layout, floor finishes and scene doors, and both tables against the export presets.
# Reads the files directly, so a broken table is named here instead of failing somewhere in the game.
const TABLE := "res://factory/rooms.json"
const ROOMS := "res://factory/rooms.gd"
const ITEMS := "res://items/items.json"
# File order feeds seeded draws. Each list must keep this relative order.
const SEQUENCES := [
	["监控室", "档案室"],
	["清洁杂物间", "包装杂物间", "员工休息室", "旧件间"],
	["旧工具间", "机体测试间", "整机测试间", "旧件间"],
	["零件库", "机体装配间"]]
const ROLES := ["start", "monitor", "archive"]
const STOCK := ["tape", "paper", "tool"]
# Values that must appear exactly once in the whole table.
const UNIQUE := {"role": ROLES, "scene_door": ["CellOne", "Storage"]}
const FLAGS := ["corner", "wall_hook", "grow_left", "home", "no_card", "door_flip"]
const POINTS := {"table": 2, "vault": 3, "spawn": 2, "crevice": 2, "service": 2}
# Number of rooms the generator expects for a field. spawn, crevice and vault follow from role.
const COUNTS := {"corner": 4, "service": 4, "crevice_y": 2, "crevice_order": 2}
var failures := 0
var areas := {}
var finishes := {}
var scene := ""

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if ok: return
	failures += 1
	push_error("Rooms: " + message)

func whole(value) -> bool:
	return (value is float or value is int) and value == floorf(value)

func stock_problems(where: String, value) -> Array[String]:
	var found: Array[String] = []
	if not value is Dictionary: return [where + " 应为 tape／paper／tool 三项"]
	for key in value:
		if key not in STOCK: found.append("%s 有未知项 %s" % [where, key])
	var sum := 0.0
	for key in STOCK:
		if not value.has(key): found.append("%s 缺少 %s" % [where, key])
		elif not whole(value[key]) or value[key] < 0: found.append("%s.%s 应为非负整数" % [where, key])
		else:
			sum += value[key]
			if fmod(value[key], 100) != 0: found.append("%s.%s 须能被 100 整除，箱内类别按百分刻度抽取" % [where, key])
	if sum > 10000: found.append(where + " 合计超过 10000")
	return found

func inside(room: String, at: Vector2) -> bool:
	return areas[room].any(func(area: Rect2): return area.grow(1).has_point(at))

func field_problems(room: String, field: String, value) -> Array[String]:
	var where := room + "." + field
	if field == "stock": return stock_problems(where, value)
	# verify_items.gd checks the item lists.
	if field in ["tools", "papers"]: return []
	if field in FLAGS: return [] if value is bool and value else [where + " 只能写 true，不适用时不写"]
	if UNIQUE.has(field):
		if value not in UNIQUE[field]: return ["%s 的值不认识：%s" % [where, value]]
		if field == "scene_door" and not scene.contains('[node name="%s" type="StaticBody2D" parent="Doors"]' % value):
			return ["%s 在场景里没有这扇门：%s" % [where, value]]
		return []
	if POINTS.has(field):
		if not value is Array or value.size() != POINTS[field] or not value.all(func(n): return n is float):
			return ["%s 应为 %d 个数字" % [where, POINTS[field]]]
		if field == "vault" and value[2] not in [0.0, 1.0, 2.0, 3.0]: return [where + " 的朝向应为 0–3"]
		return [] if inside(room, Vector2(value[0], value[1])) else [where + " 不在房间地面内"]
	match field:
		"lines":
			if not value is Array or value.is_empty() or not value.all(func(kind): return kind in ["wire", "beam"]): return [where + " 只能是 wire、beam 组成的数组"]
			return [where + " 有重复项"] if value.any(func(kind): return value.count(kind) > 1) else []
		"summary": return [] if value is String and value else [where + " 应为非空文字"]
		"crevice_order": return [] if whole(value) and value > 0 else [where + " 应为正整数"]
		"crevice_y":
			# The crevice goes on the rightmost wall. A second floor patch may cover other heights.
			var wall: Rect2 = areas[room].reduce(func(best: Rect2, area: Rect2): return area if area.end.x > best.end.x else best)
			if value is float and value > wall.position.y and value < wall.end.y: return []
			return [where + " 不在房间右墙范围内"]
	return ["%s 有未知字段 %s" % [room, field]]

static func key_counts(text: String) -> Dictionary:
	var counts := {}
	for hit in RegEx.create_from_string('"([^"]*)"\\s*:').search_all(text): counts[hit.get_string(1)] = counts.get(hit.get_string(1), 0) + 1
	return counts

# Parsing silently keeps only the last of two equal keys.
static func repeats(text: String) -> Array[String]:
	var found: Array[String] = []
	var kept := key_counts(JSON.stringify(JSON.parse_string(text)))
	var written := key_counts(text)
	for key: String in written:
		if written[key] != kept.get(key, 0): found.append("重复书写 " + key)
	return found

func problems(table) -> Array[String]:
	if not table is Dictionary or table.is_empty(): return ["rooms.json 缺失、为空或不是合法 JSON"]
	var found: Array[String] = []
	for room: String in areas:
		if not table.has(room): found.append("缺少房间 " + room)
		if not finishes.has(room): found.append("finishes.json 缺少房间 " + room)
	var seen := {}
	var counts := {}
	var orders := []
	var home := ["bedroom", "living", "dining", "foyer", "training", "washroom", "kitchen", "hall"]
	for room: String in table:
		if not areas.has(room) and table[room] is Dictionary and table[room].has("residence"):
			var role = table[room].residence
			var fields := ["residence", "desk_tool"] if role == "bedroom" else ["residence"]
			if not home.has(role) or table[room].keys() != fields:
				found.append(room + " 住宅配置错误")
			home.erase(role)
			continue
		if not areas.has(room):
			found.append("布局里没有房间 " + room)
			continue
		if not table[room] is Dictionary:
			found.append(room + " 应为字段表")
			continue
		if not table[room].has("stock"): found.append(room + " 缺少字段 stock")
		for field: String in table[room]:
			var value = table[room][field]
			found.append_array(field_problems(room, field, value))
			counts[field] = counts.get(field, 0) + 1
			if UNIQUE.has(field): seen[str([field, value])] = seen.get(str([field, value]), 0) + 1
			if field == "crevice_order": orders.append(value)
	if not home.is_empty(): found.append("缺少住宅房间 " + str(home))
	for field: String in UNIQUE:
		for value in UNIQUE[field]:
			if seen.get(str([field, value]), 0) != 1: found.append("%s 的 %s 须恰有一个房间" % [field, value])
	for field: String in COUNTS:
		if counts.get(field, 0) != COUNTS[field]: found.append("%s 须恰有 %d 个房间" % [field, COUNTS[field]])
	if orders.size() == 2 and str(orders[0]) == str(orders[1]): found.append("crevice_order 重复")
	for room: String in table:
		if not areas.has(room) or not table[room] is Dictionary: continue
		var info: Dictionary = table[room]
		for field: String in ["spawn", "crevice"]:
			if (info.get("role") in ["start"]) != info.has(field): found.append("%s：%s 只属于起点，且起点必须有" % [room, field])
		if (info.get("role") in ["monitor", "archive"]) != info.has("vault"): found.append(room + "：vault 只属于监控室与档案室，且两者必须有")
		if info.has("crevice_order") and (info.has("crevice") or info.has("crevice_y")): found.append(room + "：已有固定裂隙，不能再写 crevice_order")
	var names: Array = table.keys()
	for sequence: Array in SEQUENCES:
		var kept := names.filter(func(room): return room in sequence)
		if kept.size() == sequence.size() and kept != sequence: found.append("书写次序须为 " + "、".join(sequence))
	return found

# Each edit breaks one thing. The report must name it.
func check_detection(source: Dictionary) -> void:
	var edits := [
		["缺少住宅房间", func(t): t.erase("客厅")],
		["缺少房间 发货间", func(t): t.erase("发货间")],
		["布局里没有房间 发货問", func(t): t["发货問"] = t["发货间"]],
		["退件库 有未知字段 tabel", func(t): t["退件库"].tabel = [461.0, 862.0]],
		["试制间 缺少字段 stock", func(t): t["试制间"].erase("stock")],
		["试制间.stock 有未知项 tapes", func(t): t["试制间"].stock.tapes = 100.0],
		["试制间.stock.tape 应为非负整数", func(t): t["试制间"].stock.tape = 0.5],
		["试制间.stock.tape 须能被 100 整除", func(t): t["试制间"].stock.tape = 550.0],
		["试制间.stock 合计超过 10000", func(t): t["试制间"].stock.tape = 9900.0],
		["退件库：crevice 只属于起点", func(t):
			t["旧工具间"].erase("crevice")
			t["退件库"].crevice = [461.0, 862.0]],
		["退件库.table 应为 2 个数字", func(t): t["退件库"].table = {"1": [461.0, 862.0]}],
		["退件库.table 不在房间地面内", func(t): t["退件库"].table = [0.0, 0.0]],
		["监控室.vault 应为 3 个数字", func(t): t["监控室"].vault = [665.0, 190.0]],
		["role 的 start 须恰有一个房间", func(t): t["旧工具间"].erase("role")],
		["旧工具间.role 的值不认识：5", func(t): t["旧工具间"].role = 5.0],
		["清洁杂物间.crevice_order 应为正整数", func(t): t["清洁杂物间"].crevice_order = "2"],
		["旧工具间.scene_door 的值不认识：CellTwo", func(t): t["旧工具间"].scene_door = "CellTwo"],
		["旧件间.corner 只能写 true", func(t): t["旧件间"].corner = false],
		["corner 须恰有 4 个房间", func(t): t["旧件间"].erase("corner")],
		["零件库.lines 只能是 wire、beam", func(t): t["零件库"].lines = ["wires"]],
		["零件库.lines 有重复项", func(t): t["零件库"].lines = ["wire", "beam", "wire"]],
		["机体装配间.crevice_y 不在房间右墙范围内", func(t): t["机体装配间"].crevice_y = 445.0],
		["crevice_order 重复", func(t): t["清洁杂物间"].crevice_order = t["员工休息室"].crevice_order],
		["书写次序须为 监控室、档案室", func(t):
			var room = t["监控室"]
			t.erase("监控室")
			t["监控室"] = room]]
	for edit in edits:
		var broken := source.duplicate(true)
		edit[1].call(broken)
		var found := problems(broken)
		check(found.any(func(text: String): return text.begins_with(edit[0])), "没有指出「%s」，实际 %s" % [edit[0], found])
	check(repeats('{"甲": {"stock": 1, "stock": 2}, "乙": {"stock": 1}}') == ["重复书写 stock"], "重复的键须判红")
	for broken in [null, {}, []]: check(not problems(broken).is_empty(), "空表须判红")

func check_queries(table: Dictionary) -> void:
	var rooms = load(ROOMS)
	check(rooms.with("stock") == table.keys().filter(func(room): return areas.has(room)), "with 须取文件次序")
	check(["基地大门", "环廊"].map(rooms.behind) == ["出口", "环廊"], "大门对应门内区域")
	check(["出口", "环廊"].map(rooms.gate_of) == ["基地大门", "环廊"], "门内区域对应大门")
	# The skill page names the rooms where this skill works.
	check(load("res://player/skills.gd").CONTEXT[&"home"] == "仅在%s生效。" % "和".join(rooms.with("home")), "home 与技能说明里的房间不一致")

func preset_problems(text: String, table: String) -> Array[String]:
	var found: Array[String] = []
	var filters := 0
	var path := table.trim_prefix("res://")
	for line in text.split("\n"):
		if line.begins_with("exclude_filter="):
			for pattern in line.get_slice("\"", 1).split(","):
				pattern = pattern.strip_edges()
				# The exporter matches the whole path and the bare file name, ignoring case.
				if path.matchn(pattern) or path.get_file().matchn(pattern): found.append("第 %d 个导出预设排除了 %s：%s" % [filters, path.get_file(), pattern])
		if not line.begins_with("include_filter="): continue
		filters += 1
		if path not in line.get_slice("\"", 1).split(","): found.append("第 %d 个导出预设没有收录 %s" % [filters, path.get_file()])
	if filters == 0: found.append("没有读到导出预设")
	return found

func check_presets() -> void:
	var source := FileAccess.get_file_as_string("res://export_presets.cfg")
	for table: String in [TABLE, ITEMS]:
		for text in preset_problems(source, table): check(false, text)
		check(not preset_problems(source.replace(table.trim_prefix("res://"), ""), table).is_empty(), "漏收录须判红：" + table)
	check(not preset_problems("", TABLE).is_empty(), "没有预设须判红")
	for pattern in ["factory/rooms.json", "*.json", "a.txt, FACTORY/*", "rooms.*"]:
		check(not preset_problems('include_filter="factory/rooms.json"\nexclude_filter="%s"' % pattern, TABLE).is_empty(), "被 exclude_filter 排除须判红：" + pattern)
	check(preset_problems('include_filter="factory/rooms.json"\nexclude_filter="tools/*,tmp/*"', TABLE).is_empty(), "无关的 exclude_filter 应放行")

func run() -> void:
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://layout.json"))
	finishes = JSON.parse_string(FileAccess.get_file_as_string("res://pixel_top/finishes.json"))
	scene = FileAccess.get_file_as_string("res://factory/factory.tscn")
	for patch in layout.floors + [layout.monitoring.floor]:
		if layout.wall_layouts.has(patch[4]) or patch[4] == layout.monitoring.floor[4]:
			areas.get_or_add(patch[4], []).append(Rect2(patch[0], patch[1], patch[2], patch[3]))
	# The needle spawns beside the only sewing bench.
	check(layout.furnishings.filter(func(item): return item[0] == "sewing-bench").size() == 1, "缝纫台须恰有一张")
	var source := FileAccess.get_file_as_string(TABLE)
	var table = JSON.parse_string(source)
	var found := problems(table)
	if table is Dictionary: found += repeats(source)
	for text in found: check(false, text)
	# Every door belongs to a room. The gate still carries its old name in the layout.
	if table is Dictionary:
		for door in layout.doors + [layout.monitoring.door]:
			check(table.has(door[3]) or door[3] == "东侧大门", "门的房间名不认识：%s" % door[3])
	if found.is_empty():
		check_detection(table)
		check_queries(table)
	check_presets()
	print("Rooms: %d rooms, %d failures" % [table.size() if table is Dictionary else 0, failures])
	quit(1 if failures else 0)
