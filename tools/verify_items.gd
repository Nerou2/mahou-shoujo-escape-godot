extends SceneTree

# Checks items/items.json and the item lists in factory/rooms.json.
# Reads the files directly, so a broken table is named here instead of failing somewhere in the game.
# The uneven case is checked on an edited copy of the table, whatever the shipped weights are.
const RoomsCheck := preload("res://tools/verify_rooms.gd")
const ITEMS := "res://items/items.json"
const ROOMS := "res://factory/rooms.json"
const KINDS := ["tool", "paper", "general", "fixed"]
const FIELDS := ["name", "kind", "rarity", "base", "icon", "model", "note", "uses", "effect", "time", "weight", "share", "once"]
const BANDS := ["tape", "paper", "general", "tool"]
const LISTS := {"tools": "tool", "papers": "paper"}
# The game asks for these by id.
const REQUIRED := ["wire", "capsule", "binding_key", "master_key", "garter", "needle", "pointed_shard", "sharp_shard", "orb", "dagger"]
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if ok: return
	failures += 1
	push_error("Items: " + message)

func whole(value) -> bool:
	return (value is float or value is int) and value == floorf(value)

func number(value) -> bool:
	return value is float or value is int

# Draws still roll whole percents, so ten-thousandths must be multiples of 100.
func rate_problems(where: String, value) -> Array[String]:
	if not whole(value) or value < 0: return [where + " 应为非负整数"]
	if fmod(value, 100) != 0: return [where + " 须能被 100 整除，箱内抽取仍按百分刻度，要改先换刻度"]
	return []

func item_problems(id: String, row) -> Array[String]:
	if not row is Dictionary: return [id + " 应为字段表"]
	var found: Array[String] = []
	for field: String in row:
		if field not in FIELDS: found.append("%s 有未知字段 %s" % [id, field])
	var kind = row.get("kind")
	if kind not in KINDS: found.append(id + " 的 kind 不认识")
	if not whole(row.get("rarity")) or row.rarity < 1 or row.rarity > 3: found.append(id + ".rarity 应为 1、2、3")
	for field: String in ["name", "base", "icon", "model"]:
		if row.has(field) and (not row[field] is String or row[field].is_empty()): found.append("%s.%s 应为非空文字" % [id, field])
	if row.has("note") and not row.note is String: found.append(id + ".note 应为文字")
	if not row.has("name") and not row.has("base"): found.append(id + " 缺少 name")
	if kind == "tool" and not row.has("base"): found.append(id + " 缺少 base")
	for field: String in ["uses", "weight"]:
		if row.has(field) and (not whole(row[field]) or row[field] < 1): found.append("%s.%s 应为正整数" % [id, field])
	if row.has("effect") and (not number(row.effect) or row.effect < 0 or row.effect > 1): found.append(id + ".effect 应在 0 到 1 之间")
	if row.has("time") and (not number(row.time) or row.time <= 0): found.append(id + ".time 应为正数")
	if (kind == "general") != row.has("share"): found.append(id + "：share 只属于通用物品，且通用物品必须有")
	elif row.has("share"): found.append_array(rate_problems(id + ".share", row.share))
	if row.has("once") and (kind != "general" or not row.once is bool or not row.once): found.append(id + ".once 只能在通用物品上写 true")
	if row.has("base") and row.base is String and not ResourceLoader.exists("res://items/%s.tres" % row.base): found.append("%s 的模板不存在：%s" % [id, row.base])
	if row.has("icon") and row.icon is String and not ResourceLoader.exists("res://items/" + row.icon): found.append("%s 的图标不存在：%s" % [id, row.icon])
	var model = row.get("model", "doc_%s.glb" % id if kind == "paper" else null)
	if model is String and not ResourceLoader.exists("res://items/models/gear/" + model): found.append("%s 的模型不存在：%s" % [id, model])
	return found

func chance_problems(chances) -> Array[String]:
	if not chances is Dictionary or chances.keys() != ["bands", "rarity", "rarity_max", "placement", "common_media"]: return ["chances 应为 bands、rarity、rarity_max、placement、common_media 五项"]
	var found: Array[String] = []
	var bands = chances.bands
	if not bands is Dictionary or bands.keys() != BANDS: return ["chances.bands 应依次为 tape、paper、general、tool"]
	var sum := 0.0
	for key: String in BANDS:
		found.append_array(rate_problems("chances.bands." + key, bands[key]))
		if number(bands[key]): sum += bands[key]
	if sum != 10000: found.append("chances.bands 之和应为 10000")
	for table: String in ["rarity", "rarity_max", "placement"]:
		var rows = chances[table]
		if not rows is Array or rows.size() != 3 or not rows.all(func(row): return row is Array and row.size() == 3):
			found.append("chances.%s 应为 3 行 3 列" % table)
			continue
		for i in 3:
			sum = 0.0
			for j in 3:
				found.append_array(rate_problems("chances.%s[%d][%d]" % [table, i, j], rows[i][j]))
				if number(rows[i][j]): sum += rows[i][j]
			if sum != 10000: found.append("chances.%s 第 %d 行之和应为 10000" % [table, i + 1])
	if found.is_empty():
		for tier in 3:
			for grade in [1,2]:
				if chances.rarity_max[tier][grade] < chances.rarity[tier][grade]:
					found.append("chances.rarity_max 第 %d 行的罕见和稀有概率不能低于基础概率" % (tier+1))
	return found + media_problems(chances.common_media)

# Extra common papers and tapes: [alert, paper, tape] points, straight lines between them.
# They are rolled with randf, so they need not be whole percents.
func media_problems(steps) -> Array[String]:
	var where := "chances.common_media"
	if not steps is Array or steps.size() < 2 or not steps.all(func(step): return step is Array and step.size() == 3):
		return [where + " 应为至少两段 [警戒, 资料, 录像带]"]
	var found: Array[String] = []
	for i in steps.size():
		# The alert column is the alert level, kept to 0-100 by save_slots.gd; the other two are rates.
		var alert = steps[i][0]
		if not whole(alert) or alert < 0 or alert > 100: found.append("%s[%d][0] 应为 0 到 100 的整数" % [where, i])
		for j in [1, 2]:
			var value = steps[i][j]
			if not whole(value) or value < 0 or value > 10000: found.append("%s[%d][%d] 应为 0 到 10000 的整数" % [where, i, j])
	if not found.is_empty(): return found
	if steps[0][0] != 0: found.append(where + " 首段须从警戒 0 起")
	for i in range(1, steps.size()):
		if steps[i][0] <= steps[i - 1][0]: found.append(where + " 警戒须递增")
	if steps.back()[1] != 0 or steps.back()[2] != 0: found.append(where + " 末段须归零")
	return found

func problems(table, rooms) -> Array[String]:
	if not table is Dictionary or table.keys() != ["items", "chances", "star_pool"] or not table["items"] is Dictionary:
		return ["items.json 缺失、不是合法 JSON，或不是 items、chances、star_pool 三项"]
	if not rooms is Dictionary or rooms.is_empty(): return ["rooms.json 缺失、为空或不是合法 JSON"]
	var rows: Dictionary = table["items"]
	var found: Array[String] = []
	for id: String in rows: found.append_array(item_problems(id, rows[id]))
	found.append_array(chance_problems(table.chances))
	if not found.is_empty(): return found
	for id: String in REQUIRED:
		if not rows.has(id): found.append("缺少物品 " + id)
	for rarity in [1, 2, 3]:
		var share := 0.0
		for row: Dictionary in rows.values():
			if row.kind == "general" and row.rarity == rarity: share += row.share
		if share > table.chances.bands.general: found.append("第 %d 档通用物品的 share 之和超过通用段" % rarity)
	var pool = table.star_pool
	if not pool is Array: return found + ["star_pool 应为 id 数组"]
	for id in pool:
		var row: Dictionary = rows.get(id, {}) if id is String else {}
		var stocked: bool = row.get("kind") == "tool" or (row.get("kind") == "general" and not row.has("once"))
		if not stocked or row.rarity > 2: found.append("star_pool 里的 %s 不是可造的普通或罕见物品" % str(id))
		if pool.count(id) > 1: found.append("star_pool 重复 " + str(id))
	# Every row a draw can pick writes weight; no other row does.
	for id: String in rows:
		var drawn: bool = rows[id].kind in ["tool", "paper"] or id in pool
		if drawn != rows[id].has("weight"): found.append("%s %s weight" % [id, "缺少" if drawn else "不该写"])
	var homes := {}
	for room: String in rooms:
		var info: Dictionary = rooms[room]
		if info.has("residence"):
			if info.residence == "bedroom" and rows.get(info.get("desk_tool",""),{}).get("kind") != "tool":
				found.append(room + " 书桌缺少有效工具")
			continue
		for list: String in LISTS:
			var ids = info.get(list, [])
			var where := room + "." + list
			if not ids is Array or (info.has(list) and ids.is_empty()):
				found.append(where + " 应为非空的 id 数组，没有就不写")
				continue
			var tiers := {}
			for id in ids:
				if not id is String or not rows.has(id) or rows[id].kind != LISTS[list]:
					found.append("%s 里的 %s 不是%s" % [where, str(id), "工具" if list == "tools" else "资料"])
					continue
				if ids.count(id) > 1: found.append("%s 重复 %s" % [where, id])
				tiers[int(rows[id].rarity)] = true
				homes[id] = true
			var needed: bool = list == "tools" or info.get("role") == "archive" or info.get("stock", {}).get("paper", 0) > 0
			if needed and tiers.size() < 3: found.append("%s 须有三档稀有度" % where)
	for id: String in rows:
		if rows[id].kind in ["tool", "paper"] and not homes.has(id): found.append(id + " 没有任何房间收")
	# 物品规则: every paper is filed in the archive room, which rooms.json marks with its role.
	var archive := ""
	for room: String in rooms:
		if rooms[room].get("role") == "archive": archive = room
	if archive.is_empty(): found.append("rooms.json 缺少 role 为 archive 的房间")
	else:
		for id: String in rows:
			if rows[id].kind == "paper" and not rooms[archive].get("papers", []).has(id): found.append("%s 没有列进%s" % [id, archive])
	return found

# Each edit breaks one thing. The report must name it.
func check_detection(source: Dictionary, rooms: Dictionary) -> void:
	var edits := [
		["saw 有未知字段 room", func(t, _r): t["items"].saw.room = "旧工具间"],
		["saw 的 kind 不认识", func(t, _r): t["items"].saw.kind = "tools"],
		["saw.rarity 应为 1、2、3", func(t, _r): t["items"].saw.rarity = 1.5],
		["saw.name 应为非空文字", func(t, _r): t["items"].saw.name = 3.0],
		["saw.uses 应为正整数", func(t, _r): t["items"].saw.uses = 2.5],
		["saw.weight 应为正整数", func(t, _r): t["items"].saw.weight = 1500.5],
		["saw 缺少 weight", func(t, _r): t["items"].saw.erase("weight")],
		["packing 缺少 weight", func(t, _r): t["items"].packing.erase("weight")],
		["capsule 缺少 weight", func(t, _r): t["items"].capsule.erase("weight")],
		["orb 不该写 weight", func(t, _r): t["items"].orb.weight = 1000.0],
		["garter 不该写 weight", func(t, _r): t["items"].garter.weight = 1000.0],
		["saw.effect 应在 0 到 1 之间", func(t, _r): t["items"].saw.effect = 5.0],
		["saw.time 应为正数", func(t, _r): t["items"].saw.time = 0.0],
		["saw 缺少 base", func(t, _r): t["items"].saw.erase("base")],
		["saw 的模板不存在", func(t, _r): t["items"].saw.base = "rusty_saws"],
		["scissors 的图标不存在", func(t, _r): t["items"].scissors.icon = "shear.svg"],
		["scissors 的模型不存在", func(t, _r): t["items"].scissors.model = "scissor.glb"],
		["packing_2 的模型不存在", func(t, _r): t["items"]["packing_2"] = t["items"].packing],
		["garter.once 只能在通用物品上写 true", func(t, _r): t["items"].garter.once = true],
		["garter：share 只属于通用物品", func(t, _r): t["items"].garter.share = 100.0],
		["capsule：share 只属于通用物品", func(t, _r): t["items"].capsule.erase("share")],
		["capsule.share 应为非负整数", func(t, _r): t["items"].capsule.share = 2200.5],
		["capsule.share 须能被 100 整除", func(t, _r): t["items"].capsule.share = 2250.0],
		["第 2 档通用物品的 share 之和超过通用段", func(t, _r): t["items"].capsule.share = 3300.0],
		["缺少物品 garter", func(t, _r): t["items"].erase("garter")],
		["chances.bands 之和应为 10000", func(t, _r): t.chances.bands.tool = 1500.0],
		["chances.bands.tool 须能被 100 整除", func(t, _r): t.chances.bands.tool = 1550.0],
		["chances.bands 应依次为", func(t, _r): t.chances.bands.other = 0.0],
		["chances.rarity 第 2 行之和应为 10000", func(t, _r): t.chances.rarity[1][0] = 5600.0],
		["chances.rarity_max 第 3 行之和应为 10000", func(t, _r): t.chances.rarity_max[2][0] = 2000.0],
		["chances.rarity_max 第 1 行的罕见和稀有概率不能低于基础概率", func(t, _r): t.chances.rarity_max[0] = [5100, 1800, 3100]],
		["chances.placement[0][1] 须能被 100 整除", func(t, _r): t.chances.placement[0][1] = 1950.0],
		["chances.placement 应为 3 行 3 列", func(t, _r): t.chances.placement.pop_back()],
		["chances.common_media 应为至少两段", func(t, _r): t.chances.common_media = []],
		["chances.common_media[1][1] 应为 0 到 10000 的整数", func(t, _r): t.chances.common_media[1][1] = 800.5],
		["chances.common_media 首段须从警戒 0 起", func(t, _r): t.chances.common_media[0][0] = 10.0],
		["chances.common_media 警戒须递增", func(t, _r): t.chances.common_media[2][0] = 20.0],
		["chances.common_media[1][0] 应为 0 到 100 的整数", func(t, _r): t.chances.common_media[1][0] = 120.0],
		["chances.common_media 末段须归零", func(t, _r): t.chances.common_media[-1][1] = 100.0],
		["star_pool 里的 orb 不是可造的", func(t, _r): t.star_pool.append("orb")],
		["star_pool 里的 shears 不是可造的", func(t, _r): t.star_pool.append("shears")],
		["star_pool 里的 saws 不是可造的", func(t, _r): t.star_pool.append("saws")],
		["star_pool 重复 saw", func(t, _r): t.star_pool.append("saw")],
		["旧工具间.tools 里的 saws 不是工具", func(_t, r): r["旧工具间"].tools[0] = "saws"],
		["旧工具间.papers 里的 saw 不是资料", func(_t, r): r["旧工具间"].papers.append("saw")],
		["旧工具间.tools 应为非空的 id 数组", func(_t, r): r["旧工具间"].tools = "saw"],
		["员工休息室.papers 应为非空的 id 数组", func(_t, r): r["员工休息室"].papers = []],
		["旧工具间.tools 重复 saw", func(_t, r): r["旧工具间"].tools.append("saw")],
		["员工休息室.tools 须有三档稀有度", func(_t, r): r["员工休息室"].tools = r["员工休息室"].tools.slice(0, 1)],
		["员工休息室.papers 须有三档稀有度", func(t, r):
			r["员工休息室"].stock.paper = 100.0
			r["员工休息室"].papers = [t["items"].keys().filter(func(id): return t["items"][id].kind == "paper")[0]]],
		["packing 没有列进档案室", func(_t, r):
			for room in r.values():
				if room.get("role") == "archive": room.papers.erase("packing")],
		["packing 没有任何房间收", func(_t, r):
			for room in r.values():
				if room.has("papers"): room.papers.erase("packing")]]
	for edit in edits:
		var table := source.duplicate(true)
		var lists := rooms.duplicate(true)
		edit[1].call(table, lists)
		var found := problems(table, lists)
		check(found.any(func(text: String): return text.begins_with(edit[0])), "没有指出「%s」，实际 %s" % [edit[0], found])
	for broken in [null, {}]: check(not problems(broken, rooms).is_empty(), "空表须判红")

# Box draws take the room list and the table's weights. The seed is fixed, so the counts are stable.
func local_counts(kind: String, room: String, rarity: int, heavy: StringName) -> Dictionary:
	var loot = load("res://factory_loot.gd")
	var catalog = load("res://items/catalog.gd")
	var kept: Dictionary = catalog._rows
	if heavy != &"":
		var tilted: Dictionary = kept.duplicate(true)
		tilted[heavy]["weight"] = 1000000
		catalog._rows = tilted
	seed(1)
	var counts := {}
	for i in 200:
		var id: StringName = loot._local_item(kind, room, rarity).supply_id
		counts[id] = counts.get(id, 0) + 1
	catalog._rows = kept
	return counts

# The first room and rarity holding more than one tool; only there can a weight be seen at work.
func weight_group(catalog) -> Array:
	for room: String in catalog._lists:
		for rarity in [1, 2, 3]:
			if catalog.local("tool", room, rarity).size() > 1: return [room, rarity]
	return []

# Equal weights keep the caller's own random call, so old seeds stay the same.
func check_draws() -> void:
	var draw = load("res://items/draw.gd")
	var catalog = load("res://items/catalog.gd")
	var names := ["a", "b", "c"]
	var even := [1000, 1000, 1000]
	seed(7)
	var drawn := range(20).map(func(_i): return draw.one(names, even))
	seed(7)
	check(drawn == range(20).map(func(_i): return names.pick_random()), "等权须与 pick_random 同法同次数")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	drawn = range(20).map(func(_i): return draw.one(names, even, rng))
	rng.seed = 7
	check(drawn == range(20).map(func(_i): return names[rng.randi_range(0, 2)]), "等权须与 randi_range 同法同次数")
	check(range(50).all(func(_i): return draw.one(names, [1, 5000000, 1], rng) == "b"), "不等权须按权重抽")
	# The table's weight column must reach the room draw, so counts follow the written weights.
	var group := weight_group(catalog)
	if group.is_empty():
		print("Items: 表里没有同房同档的两件工具，权重只在 draw.one 上验证")
		return
	var ids: Array = catalog.local("tool", group[0], group[1])
	var weights: Array = catalog.weights(ids)
	var total := 0.0
	for weight in weights: total += weight
	var counts := local_counts("tool", group[0], group[1], &"")
	var off: Array[String] = []
	for i in ids.size():
		var chance: float = weights[i] / total
		var seen: int = counts.get(ids[i], 0)
		if absf(seen - 200.0 * chance) > 6.0 * sqrt(200.0 * chance * (1.0 - chance)) + 1.0:
			off.append("%s %d/200 应为 %.1f" % [ids[i], seen, 200.0 * chance])
	check(off.is_empty(), "箱内抽取应按表里的权重分：%s" % ", ".join(off))
	var heavy: StringName = ids[0]
	var tilted := local_counts("tool", group[0], group[1], heavy)
	check(tilted.get(heavy, 0) > 190, "表里的 weight 须进入箱内抽取：给 %s 写大后 %d/200" % [heavy, tilted.get(heavy, 0)])

# general_at walks the general rows of one rarity in file order; the edges come from their shares.
func general_edges(items: Dictionary) -> Array:
	var edges := []
	for rarity in [1, 2, 3]:
		var offset := 0
		for id: String in items:
			var row: Dictionary = items[id]
			if row.kind != "general" or row.rarity != rarity: continue
			var span := int(row.share) / 100
			if span < 1: continue
			edges.append([rarity, offset, StringName(id)])
			edges.append([rarity, offset + span - 1, StringName(id)])
			offset += span
		edges.append([rarity, offset, &""])
	return edges

# Band edges, read-only lists, the table's own order in pool() and local(), and one uneven-weight sequence.
func check_catalog(table: Dictionary, rooms: Dictionary) -> void:
	var catalog = load("res://items/catalog.gd")
	var draw = load("res://items/draw.gd")
	var rows: Dictionary = table["items"]
	for edge in general_edges(rows):
		check(catalog.general_at(edge[0], edge[1]) == edge[2], "通用段 %d/%d 应为 %s" % [edge[0], edge[1], edge[2]])
	check(catalog.general_at(2, -1) == &"", "通用段负偏移应为空")
	check(catalog.ids("tool").is_read_only() and catalog.ids("paper").is_read_only(), "名单应只读")
	check(catalog.local("tool", catalog._lists.keys()[0], 1).is_read_only(), "本房名单应只读")
	check(catalog.weights(catalog.ids("tool")).is_read_only(), "权重名单应只读")
	check(catalog.pool(1).is_read_only() and catalog.pool(2).is_read_only(), "星辉池名单应只读")
	check(catalog.rooms_of(catalog.ids("tool")[0]).is_read_only(), "房间归属应只读")
	check(catalog.ODDS.is_read_only() and catalog.ODDS[0].is_read_only(), "概率表应只读")
	check(catalog.MAX_ODDS.is_read_only() and catalog.MAX_ODDS[0].is_read_only(), "满档概率表应只读")
	check(catalog.COMMON_MEDIA.is_read_only() and catalog.COMMON_MEDIA[0].is_read_only(), "额外掉落表应只读")
	check(catalog._rows.is_read_only(), "物品行字典应只读")
	check(catalog.RECORDINGS.is_read_only(), "录像带名单应只读")
	var supplies = preload("res://player/star_pool.gd")
	check(supplies.COMMON == catalog.pool(1) and supplies.UNCOMMON == catalog.pool(2), "星辉池名单应取自物品表且保持次序")
	for rarity in [1, 2, 3]:
		var expected: Array = []
		for id in table.star_pool:
			if rows[id].rarity == rarity: expected.append(StringName(id))
		check(catalog.pool(rarity) == expected, "星辉池第 %d 档应等于 star_pool 按稀有度筛后的次序" % rarity)
	for room: String in rooms:
		for pair in [["tools", "tool"], ["papers", "paper"]]:
			var listed: Array = rooms[room].get(pair[0], [])
			for rarity in [1, 2, 3]:
				var expected: Array = []
				for id in listed:
					if rows[id].rarity == rarity: expected.append(StringName(id))
				check(catalog.local(pair[1], room, rarity) == expected, "%s.%s 第 %d 档应等于房间表按稀有度筛后的次序" % [room, pair[0], rarity])
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var drawn := range(40).map(func(_i): return draw.proportional(["a", "b", "c"], [2, 3, 5], rng))
	check("".join(drawn) == "ccbcccbabaabaaccbacabcacbbcbcaaacbacccaa", "不等权抽取序列应固定")

func run() -> void:
	var source := FileAccess.get_file_as_string(ITEMS)
	var table = JSON.parse_string(source)
	var rooms = JSON.parse_string(FileAccess.get_file_as_string(ROOMS))
	var found := problems(table, rooms)
	if table is Dictionary: found += RoomsCheck.repeats(source)
	for text in found: check(false, text)
	if found.is_empty():
		check_detection(table, rooms)
		check_draws()
		check_catalog(table, rooms)
	print("Items: %d items, %d failures" % [table["items"].size() if table is Dictionary and table.get("items") is Dictionary else 0, failures])
	quit(1 if failures else 0)
