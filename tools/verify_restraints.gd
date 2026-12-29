extends SceneTree

# Checks player/restraints.json against the Kind enum, and the trait list in docs/spec/restraints.md.
# Reads the files directly, so a broken table is named here instead of failing somewhere in the game.
const Binding := preload("res://player/restraint.gd")
const Traits := preload("res://player/restraint_traits.gd")
const RoomsCheck := preload("res://tools/verify_rooms.gd")
const DOC := "res://docs/spec/restraints.md"
const REQUIRED := ["name", "grade", "durability", "durability_percent", "family", "traits"]
const OPTIONAL := ["gear", "dildo_name"]
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if ok: return
	failures += 1
	push_error("Restraints: " + message)

func whole(value) -> bool:
	return (value is float or value is int) and value == floorf(value)

func text(value) -> bool:
	return value is String and not value.is_empty()

func row_problems(key: String, row) -> Array[String]:
	if not row is Dictionary: return [key + " 应为字段表"]
	var found: Array[String] = []
	for field: String in row:
		if field not in REQUIRED and field not in OPTIONAL: found.append("%s 有未知字段 %s" % [key, field])
	for field: String in REQUIRED:
		if not row.has(field): found.append("%s 缺少 %s" % [key, field])
	for field: String in ["name", "gear", "dildo_name"]:
		if row.has(field) and not text(row[field]): found.append("%s.%s 应为非空文字" % [key, field])
	if row.has("grade") and (not whole(row.grade) or row.grade < 0 or row.grade > Binding.MAX_LEVEL): found.append(key + ".grade 应为 0 到 5 的整数")
	if row.has("durability") and (not whole(row.durability) or row.durability < 1): found.append(key + ".durability 应为正整数")
	if row.has("durability_percent") and (not whole(row.durability_percent) or int(row.durability_percent) not in [80, 90, 100]): found.append(key + ".durability_percent 应为 80、90、100")
	var families: Array = Binding.Family.keys().map(func(id: String): return id.to_lower())
	if row.has("family") and (not row.family is String or row.family not in families): found.append(key + ".family 不认识")
	if row.has("traits"):
		if not row.traits is Dictionary: found.append(key + ".traits 应为谓词表")
		else:
			for id: String in row.traits:
				if id not in Traits.NAMES: found.append("%s.traits 有未登记的 %s" % [key, id])
				if not whole(row.traits[id]) or row.traits[id] < 1: found.append("%s.traits.%s 应为正整数" % [key, id])
	if text(row.get("gear")):
		var path := "res://items/%s.tres" % row.gear
		if not ResourceLoader.exists(path) or not load(path) is Binding.SensitiveEquipment: found.append("%s 的装备资源不存在：%s" % [key, row.gear])
	return found

func problems(table) -> Array[String]:
	if not table is Dictionary or table.is_empty(): return ["restraints.json 缺失、为空或不是合法 JSON"]
	var found: Array[String] = []
	for key: String in Binding.Kind:
		if not table.has(key): found.append("缺少种类 " + key)
	for key: String in table:
		if not Binding.Kind.has(key): found.append("多出种类 " + key)
		else: found.append_array(row_problems(key, table[key]))
	return found

# The first column of the table under "## 谓词" must be exactly the registered names.
func doc_problems(doc: String) -> Array[String]:
	var section := doc.replace("\r", "").get_slice("\n## 谓词\n", 1).get_slice("\n## ", 0)
	var pattern := RegEx.create_from_string("(?m)^\\| `([^`]+)` \\|")
	var listed: Array = pattern.search_all(section).map(func(hit: RegExMatch): return hit.get_string(1))
	var found: Array[String] = []
	for id: String in Traits.NAMES:
		if id not in listed: found.append("文档缺少谓词 " + id)
	for id: String in listed:
		if id not in Traits.NAMES: found.append("文档多出谓词 " + id)
	return found

# Each edit breaks one thing. The report must name it.
func check_detection(source: Dictionary, doc: String) -> void:
	var edits := [
		["缺少种类 BELT", func(t): t.erase("BELT")],
		["多出种类 STRAP", func(t): t["STRAP"] = t.BELT],
		["BELT 应为字段表", func(t): t.BELT = 1.0],
		["BELT 有未知字段 level", func(t): t.BELT.level = 2.0],
		["BELT 缺少 name", func(t): t.BELT.erase("name")],
		["BELT 缺少 grade", func(t): t.BELT.erase("grade")],
		["BELT 缺少 durability", func(t): t.BELT.erase("durability")],
		["BELT 缺少 durability_percent", func(t): t.BELT.erase("durability_percent")],
		["BELT 缺少 family", func(t): t.BELT.erase("family")],
		["BELT 缺少 traits", func(t): t.BELT.erase("traits")],
		["BELT.name 应为非空文字", func(t): t.BELT.name = ""],
		["BALL_GAG.dildo_name 应为非空文字", func(t): t.BALL_GAG.dildo_name = 1.0],
		["CROTCH_BELT.gear 应为非空文字", func(t): t.CROTCH_BELT.gear = ""],
		["BELT.grade 应为 0 到 5 的整数", func(t): t.BELT.grade = 6.0],
		["BELT.grade 应为 0 到 5 的整数", func(t): t.BELT.grade = "2"],
		["BELT.durability 应为正整数", func(t): t.BELT.durability = 60.5],
		["BELT.durability 应为正整数", func(t): t.BELT.durability = 0.0],
		["BELT.durability_percent 应为 80、90、100", func(t): t.BELT.durability_percent = 95.0],
		["BELT.family 不认识", func(t): t.BELT.family = "metal"],
		["BELT.traits 应为谓词表", func(t): t.BELT.traits = []],
		["BELT.traits 有未登记的 lockabel", func(t): t.BELT.traits = {"lockabel": 1.0}],
		["BELT.traits.lockable 应为正整数", func(t): t.BELT.traits.lockable = 0.0],
		["BELT.traits.lockable 应为正整数", func(t): t.BELT.traits.lockable = 1.5],
		["BELT.traits.lockable 应为正整数", func(t): t.BELT.traits.lockable = true],
		["CROTCH_BELT 的装备资源不存在", func(t): t.CROTCH_BELT.gear = "crotch_belts"],
		["CROTCH_BELT 的装备资源不存在", func(t): t.CROTCH_BELT.gear = "rusty_saw"]]
	for edit in edits:
		var table := source.duplicate(true)
		edit[1].call(table)
		var found := problems(table)
		check(found.any(func(message: String): return message.begins_with(edit[0])), "没有指出「%s」，实际 %s" % [edit[0], found])
	for broken in [null, {}]: check(not problems(broken).is_empty(), "空表须判红")
	var missing := doc.replace("| `special_lock` |", "| special_lock |")
	check("文档缺少谓词 special_lock" in doc_problems(missing), "文档漏列谓词须判红")
	var extra := doc.replace("| `lockable` |", "| `locked` | 多余 |\n| `lockable` |")
	check("文档多出谓词 locked" in doc_problems(extra), "文档多列谓词须判红")

# What the game reads must be what the file says.
func check_entry(table: Dictionary) -> void:
	for key: String in Binding.Kind:
		var kind: int = Binding.Kind[key]
		var row: Dictionary = table[key]
		var loaded := Traits.row(kind)
		check(loaded.name == row.name and loaded.family == Binding.Family[row.family.to_upper()] and loaded.has("gear") == row.has("gear"), key + " 读出的数据与表不符")
		for id: String in Traits.NAMES:
			check(Traits.of(kind, id) == int(row.traits.get(id, 0)), "%s 的 %s 与表不符" % [key, id])

func run() -> void:
	var source := FileAccess.get_file_as_string(Traits.PATH)
	var table = JSON.parse_string(source)
	var doc := FileAccess.get_file_as_string(DOC)
	var found := problems(table) + doc_problems(doc)
	if table is Dictionary: found += RoomsCheck.repeats(source)
	for message in found: check(false, message)
	if found.is_empty():
		check_detection(table, doc)
		check_entry(table)
	print("Restraints: %d kinds, %d failures" % [table.size() if table is Dictionary else 0, failures])
	quit(1 if failures else 0)
