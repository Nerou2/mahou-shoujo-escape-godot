extends SceneTree

# Checks player/restraints.json against the Kind enum, and the trait list in docs/spec/restraints.md.
# Reads the files directly, so a broken table is named here instead of failing somewhere in the game.
const Binding := preload("res://player/restraint.gd")
const Traits := preload("res://player/restraint_traits.gd")
const RoomsCheck := preload("res://tools/verify_rooms.gd")
const DOC := "res://docs/spec/restraints.md"
# 谓词名字写错要立刻报错，不能当 0 用掉；报错打印没法在进程内观测，所以守 of() 的判断本身。
const ENTRY := "res://player/restraint_traits.gd"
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
	if row.has("family") and (not row.family is String or row.family != row.family.to_lower() or not Binding.Family.has(row.family.to_upper())): found.append(key + ".family 不认识，只写小写的 other、leather、cuff、collar、rope")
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
func detect(source: Dictionary, prefix: String, mutate: Callable) -> void:
	var table := source.duplicate(true)
	mutate.call(table)
	var found := problems(table)
	check(found.any(func(message: String): return message.begins_with(prefix)), "没有指出「%s」，实际 %s" % [prefix, found])

# 表规则的反例：每处改坏，problems() 都要点名。
func check_table_detection(source: Dictionary) -> void:
	var edits := [
		["缺少种类 BELT", func(t): t.erase("BELT")],
		["多出种类 STRAP", func(t): t["STRAP"] = t.BELT],
		["BELT 应为字段表", func(t): t.BELT = 1.0],
		["BELT 有未知字段 level", func(t): t.BELT.level = 2.0],
		["BELT.name 应为非空文字", func(t): t.BELT.name = ""],
		["BALL_GAG.dildo_name 应为非空文字", func(t): t.BALL_GAG.dildo_name = 1.0],
		["CROTCH_BELT.gear 应为非空文字", func(t): t.CROTCH_BELT.gear = ""],
		["BELT.traits 应为谓词表", func(t): t.BELT.traits = []],
		["BELT.traits 有未登记的 lockabel", func(t): t.BELT.traits = {"lockabel": 1.0}],
		["CROTCH_BELT 的装备资源不存在", func(t): t.CROTCH_BELT.gear = "crotch_belts"],
		["CROTCH_BELT 的装备资源不存在", func(t): t.CROTCH_BELT.gear = "rusty_saw"]]
	for edit in edits: detect(source, edit[0], edit[1])
	for value in [6.0, "2"]: detect(source, "BELT.grade 应为 0 到 5 的整数", func(t): t.BELT.grade = value)
	for value in [60.5, 0.0]: detect(source, "BELT.durability 应为正整数", func(t): t.BELT.durability = value)
	detect(source, "BELT.durability_percent 应为 80、90、100", func(t): t.BELT.durability_percent = 95.0)
	for value in ["metal", "LEATHER", 2.0]: detect(source, "BELT.family 不认识，只写小写", func(t): t.BELT.family = value)
	for value in [0.0, 1.5, true]: detect(source, "BELT.traits.lockable 应为正整数", func(t): t.BELT.traits.lockable = value)
	for field: String in REQUIRED: detect(source, "BELT 缺少 " + field, func(t): t.BELT.erase(field))
	for broken in [null, {}]: check(not problems(broken).is_empty(), "空表须判红")

# 文档清单的反例：漏列、多列都要点名。
func check_doc_detection(doc: String) -> void:
	var missing := doc.replace("| `special_lock` |", "| special_lock |")
	check("文档缺少谓词 special_lock" in doc_problems(missing), "文档漏列谓词须判红")
	var extra := doc.replace("| `lockable` |", "| `locked` | 多余 |\n| `lockable` |")
	check("文档多出谓词 locked" in doc_problems(extra), "文档多列谓词须判红")

# 未登记的谓词名不能当 0 悄悄用掉（契约第 3 节）。守住 of() 里的那段判断。
func guard_problems(source: String) -> Array[String]:
	var body := source.get_slice("func of(", 1).get_slice("\nstatic func ", 0)
	if body.is_empty(): return ["restraint_traits.gd 里找不到 of()"]
	var found: Array[String] = []
	if not "name not in NAMES" in body: found.append("of() 须先把名字和 NAMES 比一遍")
	if not "push_error" in body: found.append("of() 对没登记的名字须 push_error，不能当 0")
	return found

# 守门本身也要能红：去掉 push_error 就抓不住了。
func check_guard_detection(entry: String) -> void:
	check(not guard_problems(entry.replace("push_error(", "print(")).is_empty(), "of() 去掉 push_error 须判红")

# 游戏读到的行须与文件相同。行都读不到时不再往下构造，免得刷屏。
func check_entry(table: Dictionary) -> void:
	var readable := true
	for key: String in Binding.Kind:
		var loaded := Traits.row(Binding.Kind[key])
		check(not loaded.is_empty(), key + " 读不到表")
		readable = readable and not loaded.is_empty()
	if not readable: return
	for key: String in Binding.Kind: check_row(key, table[key])

# 一行读出来之后逐条规则检查；每条规则一个方法。
func check_row(key: String, row: Dictionary) -> void:
	var kind: int = Binding.Kind[key]
	var loaded := Traits.row(kind)
	check(loaded.name == row.name and loaded.family is int and loaded.family == Binding.Family[row.family.to_upper()] and loaded.has("gear") == row.has("gear"), key + " 读出的数据与表不符")
	check(loaded.is_read_only(), key + " 的行须只读")
	check_gear(key, loaded)
	check_traits(key, kind, row)
	check_name(key, kind, row)
	check_dildo(key, kind, row)
	check_lock(key, kind, row)

# gear 写的是 items/ 下的感应装备模板，入口要真的加载成资源。
func check_gear(key: String, loaded: Dictionary) -> void:
	if loaded.has("gear"): check(loaded.gear is Binding.SensitiveEquipment, key + " 的 gear 须读成装备资源")

# 没写的谓词是 0；写了的按表返回。
func check_traits(key: String, kind: int, row: Dictionary) -> void:
	for id: String in Traits.NAMES:
		check(Traits.of(kind, id) == int(row.traits.get(id, 0)), "%s 的 %s 与表不符" % [key, id])

# 分档前缀由代码拼，表里只写基名。
func check_name(key: String, kind: int, row: Dictionary) -> void:
	if not Binding.graded_name(kind): return
	check(not Binding.BELT_GRADES.any(func(prefix: String): return String(row.name).begins_with(prefix)), key + " 的名字已由代码加档位前缀，表里只写基名")

# 假阳具款只有口部件才有。
func check_dildo(key: String, kind: int, row: Dictionary) -> void:
	if row.has("dildo_name"): check(kind in Binding.MOUTH_KINDS, key + " 写了 dildo_name，却不是口部件")

# 写了能上锁的，戴上锁得真的存得住；锁种跟着 special_lock 走。
func check_lock(key: String, kind: int, row: Dictionary) -> void:
	var item := Binding.new(kind)
	item.has_lock = true
	if int(row.traits.get("lockable", 0)) > 0: check(item.has_lock, key + " 写了 lockable，戴上锁却存不住")
	if not item.has_lock: return
	var lock: StringName = &"special_restraint" if int(row.traits.get("special_lock", 0)) > 0 else &"restraint"
	check(item.lock_kind == lock, "%s 锁上后的锁种应为 %s，实际 %s" % [key, lock, item.lock_kind])

func run() -> void:
	var source := FileAccess.get_file_as_string(Traits.PATH)
	var table = JSON.parse_string(source)
	var doc := FileAccess.get_file_as_string(DOC)
	var entry := FileAccess.get_file_as_string(ENTRY)
	var found := problems(table) + doc_problems(doc) + guard_problems(entry)
	if table is Dictionary: found += RoomsCheck.repeats(source)
	for message in found: check(false, message)
	if found.is_empty():
		check_table_detection(table)
		check_doc_detection(doc)
		check_guard_detection(entry)
		check_entry(table)
	print("Restraints: %d kinds, %d failures" % [table.size() if table is Dictionary else 0, failures])
	quit(1 if failures else 0)
