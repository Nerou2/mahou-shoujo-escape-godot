extends SceneTree

# Checks player/restraints.json against the Kind enum, and the trait list in docs/spec/restraints.md.
# Reads the files directly, so a broken table is named here instead of failing somewhere in the game.
# 静态检查：产品脚本不得用名单按种类判断；每个谓词要有调用者，问到的名称要登记过。
const Binding := preload("res://player/restraint.gd")
const Traits := preload("res://player/restraint_traits.gd")
const RoomsCheck := preload("res://tools/verify_rooms.gd")
const DOC := "res://docs/spec/restraints.md"
# 谓词名字写错要立刻报错，不能当 0 用掉；报错打印没法在进程内观测，所以守 of() 的判断本身。
const ENTRY := "res://player/restraint_traits.gd"
const REQUIRED := ["name", "grade", "durability", "durability_percent", "family", "traits"]
const OPTIONAL := ["gear", "dildo_name"]
# 这几种逃出时不计奖励，可以不写 escape_worth；别的种类漏写就拿不到奖励。
const NO_ESCAPE_WORTH := ["GARTER", "SHOULDER_STRAP"]
# 这些顶层目录不是产品代码。
const NOT_PRODUCT := ["tools", "tmp", "art_source", "contrib", "third_party", "build"]
# 按“文件＋常量名”登记的查表。槽位表（_BY_SLOT）之外只许按种类取值，不许 .has()／in 当名单。
const TABLES := {
	"res://player/restraint.gd": ["FACE_PINS", "ZIPPERS", "K9_IDS", "CUFFS_BY_SLOT", "CHOICES_BY_SLOT"],
	"res://factory/body_inspector.gd": ["ModelPaths", "TAKE_OFF_WORD"],
	"res://factory/gear_marks.gd": ["ByKind"],
	"res://factory/guide_catalog.gd": ["BINDINGS", "GUIDE_LEVELS"],
	"res://factory/event_log.gd": ["PUT_ON", "NAME_HAS_SITE"],
	"res://factory/binding_audio.gd": ["SOUND"],
	"res://factory/exhibit_view.gd": ["FRONT_VIEW"],
}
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

func worth_problems(table: Dictionary) -> Array[String]:
	var found: Array[String] = []
	for key: String in table:
		if key not in NO_ESCAPE_WORTH and not table[key].traits.has("escape_worth"): found.append(key + " 没写 escape_worth")
	return found

func product_sources(dir := "res://") -> Dictionary:
	var sources := {}
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".gd"): sources[dir.path_join(file)] = FileAccess.get_file_as_string(dir.path_join(file))
	for child in DirAccess.get_directories_at(dir):
		if child.begins_with(".") or (dir == "res://" and child in NOT_PRODUCT): continue
		sources.merge(product_sources(dir.path_join(child)))
	return sources

# 去掉注释；keep_strings 为 false 时字符串内容也清空。行数不变。
func scrub(source: String, keep_strings := false) -> String:
	var token := RegEx.create_from_string("\"\"\"[\\s\\S]*?\"\"\"|\"(?:\\\\.|[^\"\\\\\\n])*\"|'(?:\\\\.|[^'\\\\\\n])*'|#[^\\n]*")
	var parts := PackedStringArray()
	var from := 0
	for hit in token.search_all(source.replace("\r", "")):
		var found := hit.get_string()
		parts.append(source.replace("\r", "").substr(from, hit.get_start() - from))
		if not found.begins_with("#"): parts.append(found if keep_strings else "\"\"" + "\n".repeat(found.count("\n")))
		from = hit.get_end()
	parts.append(source.replace("\r", "").substr(from))
	return "".join(parts)

# 括号没闭合或行尾有反斜杠的并成一句：[起始行号, 文字, 缩进]。
func statements(source: String) -> Array:
	var out := []
	var buffer := ""
	var start := 0
	var depth := 0
	var lines := scrub(source).split("\n")
	for i in lines.size():
		var line := lines[i]
		if buffer.is_empty(): start = i + 1
		var joined := line.strip_edges(false, true).ends_with("\\")
		buffer += (" " if buffer else "") + (line.strip_edges(false, true).trim_suffix("\\") if joined else line)
		for opener in ["(", "[", "{"]: depth += line.count(opener)
		for closer in [")", "]", "}"]: depth -= line.count(closer)
		if depth <= 0 and not joined:
			out.append([start, buffer, buffer.length() - buffer.lstrip("\t").length()])
			buffer = ""
			depth = 0
	return out

func distinct(hits: Array, group := 1) -> Array:
	var found := []
	for hit: RegExMatch in hits:
		if hit.get_string(group) not in found: found.append(hit.get_string(group))
	return found

# 种类名单的七种写法。判不出：隔几行才合到一起的同果分支、先存变量再比、用整数代替枚举名。
func list_problems(sources: Dictionary) -> Array[String]:
	var k := "(?:[A-Za-z_]\\w*\\.)*Kind\\.(%s)\\b" % "|".join(PackedStringArray(Binding.Kind.keys()))
	var looked_up: Array = []
	for names: Array in TABLES.values(): looked_up.append_array(names.filter(func(id: String): return not id.ends_with("_BY_SLOT")))
	var re := func(pattern: String) -> RegEx: return RegEx.create_from_string(pattern)
	var constant: RegEx = re.call("^const (\\w+)")
	var array: RegEx = re.call("\\[[^\\[\\]]*\\]")
	var kind: RegEx = re.call(k)
	var family: RegEx = re.call("(?:[A-Za-z_]\\w*\\.)*Family\\.(\\w+)")
	var pair: RegEx = re.call("Kind\\.\\w+\\s*:")
	var key: RegEx = re.call(k + "\\s*:(?!=)")
	var arm: RegEx = re.call("^(" + k + "\\s*,\\s*)+" + k + "\\s*:")
	var compare: RegEx = re.call("((?:[A-Za-z_]\\w*(?:\\[[^\\[\\]]*\\]|\\([^()]*\\))?\\.)*[A-Za-z_]\\w*(?:\\([^()]*\\))?)\\s*(==|!=)\\s*" + k)
	var ternary: RegEx = re.call(" if .* else .*")
	var either: RegEx = re.call("\\bor\\b")
	var as_list: RegEx = re.call("\\b(%s)\\.has\\(|\\bin (?:[A-Za-z_]\\w*\\.)*(%s)\\b" % ["|".join(PackedStringArray(looked_up)), "|".join(PackedStringArray(looked_up))])
	var single: RegEx = re.call("^(?:el)?if (.*?)==\\s*" + k + "\\s*:\\s*(.*)$")
	var found: Array[String] = []
	for path: String in sources:
		var all := statements(sources[path])
		for i in all.size():
			var s: String = all[i][1]
			var at := "%s:%d " % [path, all[i][0]]
			var named := constant.search(s)
			if named and named.get_string(1) in TABLES.get(path, []): continue
			for hit in array.search_all(s):
				var kinds := distinct(kind.search_all(hit.get_string()))
				if kinds.size() > 1 and not pair.search(hit.get_string()): found.append(at + "数组里列了多种种类 " + ",".join(PackedStringArray(kinds)))
				var families := distinct(family.search_all(hit.get_string()))
				if families.size() > 1 and not "primary" in s: found.append(at + "数组里列了多种材质 " + ",".join(PackedStringArray(families)))
			var keys := distinct(key.search_all(s))
			if keys.size() > 1 and "{" in s: found.append(at + "以多种种类为键的字典没有登记 " + ",".join(PackedStringArray(keys)))
			if arm.search(s.strip_edges()): found.append(at + "match 一个分支列了多种种类")
			var compared := {}
			for hit in compare.search_all(s):
				if not hit.get_string(1).ends_with("Kind"): compared.get_or_add(hit.get_string(1), []).append(hit)
			var rest := s.strip_edges().trim_prefix("el").trim_prefix("if")
			if not ternary.search(rest) or either.search(s):
				for subject: String in compared:
					var kinds := distinct(compared[subject], 3)
					if kinds.size() > 1: found.append(at + "同一对象连比多种种类 " + subject + " " + ",".join(PackedStringArray(kinds)))
			var table := as_list.search(s)
			if table and not s.strip_edges().begins_with("for "): found.append(at + "拿查表当名单 " + table.get_string().strip_edges())
			if i + 1 >= all.size() or all[i][2] != all[i + 1][2]: continue
			var first := single.search(s.strip_edges())
			var second := single.search(all[i + 1][1].strip_edges())
			if first and second and first.get_string(1) == second.get_string(1) and not second.get_string(3).is_empty():
				var body: String = first.get_string(3) if first.get_string(3) else all[i + 1][1]
				if body == second.get_string(3): found.append(at + "相邻分支各比一种、做的事相同 %s,%s" % [first.get_string(2), second.get_string(2)])
	return found

# 登记的查表必须还在那个文件里，且有地方读它。
func table_problems(sources: Dictionary) -> Array[String]:
	var everything := "\n".join(PackedStringArray(sources.values().map(func(source: String): return scrub(source))))
	var found: Array[String] = []
	for path: String in TABLES:
		for id: String in TABLES[path]:
			if not RegEx.create_from_string("(?m)^const %s\\b" % id).search(sources.get(path, "").replace("\r", "")): found.append("登记的查表找不到 %s %s" % [path, id])
			elif RegEx.create_from_string("\\b%s\\b" % id).search_all(everything).size() < 2: found.append("登记的查表没有地方读 %s %s" % [path, id])
	return found

# 谓词名在产品代码里一律写字面量，这里按字面量找调用者。
func caller_problems(sources: Dictionary) -> Array[String]:
	var call := RegEx.create_from_string("(?:\\btrait_of\\(\\s*|\\bTraits\\.of\\([^\\n]*?,\\s*)\"(\\w+)\"\\s*\\)")
	var asked := {}
	var found: Array[String] = []
	for path: String in sources:
		for hit in call.search_all(scrub(sources[path], true)):
			var id := hit.get_string(1)
			asked[id] = true
			if id not in Traits.NAMES: found.append("%s 问了没登记的谓词 %s" % [path, id])
	for id: String in Traits.NAMES:
		if not asked.has(id): found.append("谓词没有调用者 " + id)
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

# 名单检查的反例与正例：每种写法各造一段，前者必须点名，后者不许误报。
func check_list_detection() -> void:
	var here := "res://factory/probe.gd"
	var red := {
		"数组里列了多种种类": ["\tif item.kind in [Binding.Kind.BELT, Binding.Kind.ROPE]: pass", "\tvar a := [Kind.BELT,\n\t\tKind.ROPE]", "const CHOICES_BY_SLOT := {&\"m\": [Kind.BELT, Kind.ROPE]}"],
		"数组里列了多种材质": ["\tif item.family in [Family.LEATHER, Family.ROPE]: pass"],
		"以多种种类为键的字典": ["const D := {Kind.BELT: 1, Kind.ROPE: 2}"],
		"match 一个分支列了多种种类": ["\t\tKind.BELT, Kind.ROPE: return 1"],
		"同一对象连比多种种类": ["\tif item.kind == Kind.BELT or item.kind == Kind.ROPE: pass", "\tif item.kind != Kind.BELT and item.kind != Kind.ROPE: pass"],
		"拿查表当名单": ["\tif Binding.ZIPPERS.has(item.kind): pass", "\tif item.kind in Gear.ByKind: pass"],
		"相邻分支各比一种": ["\tif kind == Kind.BELT: return 1\n\tif kind == Kind.ROPE: return 1"],
	}
	for rule: String in red:
		for snippet: String in red[rule]:
			check(list_problems({here: snippet}).any(func(message: String): return rule in message), "静态检查没有指出「%s」：%s" % [rule, snippet])
	for snippet: String in ["\tif item.kind == Kind.BELT: pass", "\tif a.kind == Kind.BELT and b.kind == Kind.ROPE: pass", "\tvar a := [Kind.BELT]",
			"\tif item.trait_of(\"tape\"): pass", "\t# [Kind.BELT, Kind.ROPE]", "\tvar s := \"[Kind.BELT, Kind.ROPE]\"", "\tif k in [Patrol.Kind.IRON, Patrol.Kind.DRONE]: pass",
			"\tif item.family == Family.ROPE: pass", "\tvar x = Gear.ByKind[item.kind]", "\tif kind == Kind.BELT: return 1\n\tif kind == Kind.ROPE: return 2"]:
		check(list_problems({here: snippet}).is_empty(), "静态检查误报：" + snippet)
	check(list_problems({"res://player/restraint.gd": "const CHOICES_BY_SLOT := {&\"m\": [Kind.BELT, Kind.ROPE]}"}).is_empty(), "登记过的查表不该判红")

# 登记的查表删掉定义或没人读，都要点名。
func check_registry_detection(sources: Dictionary) -> void:
	var path := "res://factory/binding_audio.gd"
	var gone := sources.duplicate()
	gone[path] = sources[path].replace("const SOUND ", "const SOUNDS ")
	check(table_problems(gone).any(func(message: String): return message.begins_with("登记的查表找不到") and message.ends_with("SOUND")), "登记的查表改名须判红")
	var unread := sources.duplicate()
	unread[path] = sources[path].replace("SOUND.get(", "OTHER.get(").replace("return sound", "return OTHER")
	check(table_problems(unread).any(func(message: String): return message.begins_with("登记的查表没有地方读") and message.ends_with("SOUND")), "登记的查表没人读须判红")

# 问了没登记的名称、谓词没人问，都要点名。
func check_caller_detection(sources: Dictionary) -> void:
	for asked: String in ["item.trait_of(\"tapes\")", "Binding.Traits.of(rows.get(\"kind\", -1), \"tapes\")"]:
		var extra := sources.duplicate()
		extra["res://factory/probe.gd"] = "\tif %s: pass" % asked
		check(caller_problems(extra).any(func(message: String): return message.ends_with("问了没登记的谓词 tapes")), "问了没登记的名称须判红：" + asked)
	var dropped := {}
	for path: String in sources: dropped[path] = sources[path].replace("\"metal\"", "\"weakens\"")
	check("谓词没有调用者 metal" in caller_problems(dropped), "没有调用者的谓词须判红")

func check_worth_detection(source: Dictionary) -> void:
	var table := source.duplicate(true)
	table.BELT.traits.erase("escape_worth")
	check("BELT 没写 escape_worth" in worth_problems(table), "漏写 escape_worth 须判红")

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
	if not Binding.Traits.of(kind, "graded_name"): return
	check(not Binding.BELT_GRADES.any(func(prefix: String): return String(row.name).begins_with(prefix)), key + " 的名字已由代码加档位前缀，表里只写基名")

# 假阳具款只有口部件才有。
func check_dildo(key: String, kind: int, row: Dictionary) -> void:
	if row.has("dildo_name"): check(Binding.Traits.of(kind, "mouth_piece"), key + " 写了 dildo_name，却不是口部件")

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
	var sources := product_sources()
	for message in list_problems(sources) + table_problems(sources) + caller_problems(sources): check(false, message)
	check_list_detection()
	check_registry_detection(sources)
	check_caller_detection(sources)
	if found.is_empty(): found += worth_problems(table)
	for message in found: check(false, message)
	if found.is_empty():
		check_worth_detection(table)
		check_table_detection(table)
		check_doc_detection(doc)
		check_guard_detection(entry)
		check_entry(table)
	print("Restraints: %d kinds, %d failures" % [table.size() if table is Dictionary else 0, failures])
	quit(1 if failures else 0)
