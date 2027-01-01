extends SceneTree

# Checks player/restraints.json against the Kind enum, and the trait list in docs/spec/restraints.md.
# Reads the files directly, so a broken table is named here instead of failing somewhere in the game.
# 静态检查：产品脚本不得用名单按种类判断；每个谓词要有调用者，问到的名称要登记过。
# 全身谓词另在真实身体类上逐项核对取值；换掉的旧汇总名不得再出现。
const Binding := preload("res://player/restraint.gd")
const Traits := preload("res://player/restraint_traits.gd")
const RoomsCheck := preload("res://tools/verify_rooms.gd")
const DOC := "res://docs/spec/restraints.md"
const BODY := "res://player/body_parts.gd"
const Body := preload("res://player/body_parts.gd")
# 全身谓词换掉的旧名称。写成标识符一律红；不是谓词名的那些，写成整段字符串（按名字取值）也红。
const RETIRED := ["arm_grade", "leg_grade", "leg_impairment", "fully_bound", "ankles_only", "hands_bound", "feet_bound",
	"ankles_together", "blindfold_level", "gag_pressure", "gag_cast_chance", "breathless"]
# 静态检查的用例写在这个假文件里，不落盘。
const PROBE := "res://factory/probe.gd"
# 谓词名字写错要立刻报错，不能当 0 用掉；报错打印没法在进程内观测，所以守 of() 的判断本身。
const ENTRY := "res://player/restraint_traits.gd"
const REQUIRED := ["name", "grade", "durability", "durability_percent", "family", "traits"]
const OPTIONAL := ["gear", "dildo_name"]
# These components never award coins independently.
const NO_ESCAPE_WORTH := ["GARTER", "SHOULDER_STRAP", "PLUG_CORE"]
const NOT_LOCKABLE := ["PLUG_CORE", "LATEX_SUIT_II", "CLOTH_GAG", "CLOTH_WAD", "X_GAG"]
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

# The first column of the tables under "## 谓词" and "## 全身谓词" must be exactly the registered names.
func doc_problems(doc: String) -> Array[String]:
	var pattern := RegEx.create_from_string("(?m)^\\| `([^`]+)` \\|")
	var found: Array[String] = []
	for table in [["谓词", Traits.NAMES], ["全身谓词", Traits.BODY_NAMES]]:
		var section := doc.replace("\r", "").get_slice("\n## %s\n" % table[0], 1).get_slice("\n## ", 0)
		var listed: Array = pattern.search_all(section).map(func(hit: RegExMatch): return hit.get_string(1))
		for id: String in table[1]:
			if id not in listed: found.append("文档缺少%s %s" % [table[0], id])
		for id: String in listed:
			if id not in table[1]: found.append("文档多出%s %s" % [table[0], id])
	return found

# “嘴有没有被占”靠全身谓词 mouth_bound 大于 0 判断，能占嘴的种类都得写它。
func mouth_problems(table: Dictionary) -> Array[String]:
	var found: Array[String] = []
	for key: String in table:
		var traits: Dictionary = table[key].traits
		if (traits.has("mouth_piece") or key == "LATEX_SUIT_II") and traits.get("mouth_bound", 0) <= 0:
			found.append(key + " 占嘴却没写 mouth_bound")
	return found

func retired_problems(sources: Dictionary) -> Array[String]:
	var alt := "|".join(PackedStringArray(RETIRED))
	var gone := "|".join(PackedStringArray(RETIRED.filter(func(id: String): return id not in Traits.BODY_NAMES)))
	var used := RegEx.create_from_string("\\b(%s)\\b" % alt)
	var named := RegEx.create_from_string("[\"'](%s)[\"']" % gone)
	# 与新谓词同名的旧属性：只在按名取值的写法里算旧名（get、set、call、call_deferred、set_deferred、has_method 的第一个参数，或下标）。
	var same := "|".join(PackedStringArray(RETIRED.filter(func(id: String): return id in Traits.BODY_NAMES)))
	var fetched := RegEx.create_from_string("(?:\\b(?:get|set|call|call_deferred|set_deferred|has_method)\\(\\s*&?|[\\w)\\]]\\[&?)(?:\"(%s)\"|'(%s)')" % [same, same])
	var found: Array[String] = []
	for path: String in sources:
		for hit in used.search_all(scrub(sources[path])) + named.search_all(scrub(sources[path], true)):
			found.append("%s 用了换掉的旧名称 %s" % [path, hit.get_string(1)])
		for hit in fetched.search_all(scrub(sources[path], true)):
			found.append("%s 用了换掉的旧名称 %s" % [path, hit.get_string(1) + hit.get_string(2)])
	return found

func worth_problems(table: Dictionary) -> Array[String]:
	var found: Array[String] = []
	for key: String in table:
		if key not in NO_ESCAPE_WORTH and not table[key].traits.has("escape_worth"): found.append(key + " 没写 escape_worth")
	for name in NO_ESCAPE_WORTH:
		if not table.has(name): found.append(name + " 在豁免名单里却不在表中")
		elif table[name].traits.has("escape_worth"): found.append(name + " 不该写 escape_worth")
	return found

# 能上锁按规则判：绳索、胶带、饰品不写 lockable；其余都写，NOT_LOCKABLE 里的例外不写。
func lock_problems(table: Dictionary) -> Array[String]:
	var found: Array[String] = []
	for key: String in NOT_LOCKABLE:
		if not table.has(key): found.append(key + " 在不能上锁的例外名单里却不在表中")
		elif table[key].traits.has("lockable"): found.append(key + " 在不能上锁的例外名单里却写了 lockable")
	for key: String in table:
		var row: Dictionary = table[key]
		var banned: bool = row.family == "rope" or row.traits.has("tape") or row.traits.has("accessory") or key in NOT_LOCKABLE
		if row.traits.has("lockable") == banned: found.append(key + (" 不该写 lockable" if banned else " 应写 lockable"))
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

# 括号没闭合或行尾有反斜杠的并成一句：[起始行号, 文字, 缩进]。断句按去掉字符串的文本算；keep 为 true 时文字保留字符串，供比较「做的事」用。
func statements(source: String, keep := false) -> Array:
	var out := []
	var buffer := ""
	var start := 0
	var depth := 0
	var plain := scrub(source).split("\n")
	var lines := scrub(source, keep).split("\n")
	for i in lines.size():
		var line := lines[i]
		var code := plain[i]
		if buffer.is_empty(): start = i + 1
		var joined := code.strip_edges(false, true).ends_with("\\")
		buffer += (" " if buffer else "") + (line.strip_edges(false, true).trim_suffix("\\") if joined else line)
		for opener in ["(", "[", "{"]: depth += code.count(opener)
		for closer in [")", "]", "}"]: depth -= code.count(closer)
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

# 种类名单的写法。判不出：整数代替枚举名（产品里其它整数种类与之同形，如 line_traps.gd 的 d.kind）。
func list_problems(sources: Dictionary) -> Array[String]:
	var alt := "|".join(PackedStringArray(Binding.Kind.keys()))
	var k := "(?:[A-Za-z_]\\w*\\.)*Kind\\.(%s)\\b" % alt
	var looked_up: Array = []
	for table_names: Array in TABLES.values(): looked_up.append_array(table_names.filter(func(id: String): return not id.ends_with("_BY_SLOT")))
	var re := func(pattern: String) -> RegEx: return RegEx.create_from_string(pattern)
	var constant: RegEx = re.call("^(?:static )?(?:const|var) (\\w+)")
	var array: RegEx = re.call("\\[[^\\[\\]]*\\]")
	var kind: RegEx = re.call(k)
	var family: RegEx = re.call("(?:[A-Za-z_]\\w*\\.)*Family\\.(\\w+)")
	# 主材质取值范围：同一条语句里出现 primary（变量或 primary_family 都算），且材质正好是皮革与绳索，才放行。
	var primary: RegEx = re.call("primary")
	var pair: RegEx = re.call("Kind\\.\\w+\\s*:")
	var key: RegEx = re.call(k + "\\s*:(?!=)")
	var arm: RegEx = re.call("^(" + k + "\\s*,\\s*)+" + k + "\\s*:")
	var compare: RegEx = re.call("((?:[A-Za-z_]\\w*(?:\\[[^\\[\\]]*\\]|\\([^()]*\\))?\\.)*[A-Za-z_]\\w*(?:\\([^()]*\\))?)\\s*(==|!=)\\s*" + k)
	var branch_if: RegEx = re.call("^(?:el)?if (.*?)==\\s*" + k + "\\s*:\\s*(.*)$")
	var branch_arm: RegEx = re.call("^" + k + "\\s*:\\s*(.*)$")
	var as_list: RegEx = re.call("\\b(%s)\\.has\\(|\\bin (?:[A-Za-z_]\\w*\\.)*(%s)\\b" % ["|".join(PackedStringArray(looked_up)), "|".join(PackedStringArray(looked_up))])
	var quoted: RegEx = re.call("\"(%s)\"" % alt)
	var by_name: RegEx = re.call("Kind\\[\\s*\"(%s)\"\\s*\\]" % alt)
	var found: Array[String] = []
	for path: String in sources:
		var all := statements(expand_aliases(sources[path], alt))
		# 与 all 一一对应（断句相同），只是文字保留字符串；分支比「做的事」用它。
		var kept := statements(expand_aliases(sources[path], alt, true), true)
		for i in all.size():
			var s: String = all[i][1]
			var at := "%s:%d " % [path, all[i][0]]
			var named := constant.search(s)
			if named and named.get_string(1) in TABLES.get(path, []): continue
			for hit in array.search_all(s):
				var kinds := distinct(kind.search_all(hit.get_string()))
				if kinds.size() > 1 and not pair.search(hit.get_string()): found.append(at + "数组里列了多种种类 " + ",".join(PackedStringArray(kinds)))
				var families := distinct(family.search_all(hit.get_string()))
				var main := families.size() == 2 and families.has("LEATHER") and families.has("ROPE") and primary.search(s)
				if families.size() > 1 and not main: found.append(at + "数组里列了多种材质 " + ",".join(PackedStringArray(families)))
			var keys := distinct(key.search_all(s))
			if keys.size() > 1 and "{" in s: found.append(at + "以多种种类为键的字典没有登记 " + ",".join(PackedStringArray(keys)))
			if arm.search(s.strip_edges()): found.append(at + "match 一个分支列了多种种类")
			var compared := {}
			for hit in compare.search_all(s):
				if not hit.get_string(1).ends_with("Kind"): compared.get_or_add(hit.get_string(1), []).append(hit)
			for subject: String in compared:
				var kinds := distinct(compared[subject], 3)
				if kinds.size() > 1: found.append(at + "同一对象连比多种种类 " + subject + " " + ",".join(PackedStringArray(kinds)))
			var table := as_list.search(s)
			if table and not s.strip_edges().begins_with("for "): found.append(at + "拿查表当名单 " + table.get_string().strip_edges())
			var nxt := i + 1
			while nxt < all.size() and all[nxt][2] > all[i][2]: nxt += 1
			if nxt >= all.size() or all[nxt][2] != all[i][2]: continue
			var first := branch(kept, i, branch_if, branch_arm)
			var second := branch(kept, nxt, branch_if, branch_arm)
			if first and second and first.subject == second.subject and first.kind != second.kind and not first.body.is_empty() and first.body == second.body:
				found.append(at + "相邻分支各比一种、做的事相同 %s,%s" % [first.kind, second.kind])
		# 按名字写的名单：字符串里的种类名（scrub 保留字符串），以及 Kind["名"] 取值。
		var text := scrub(sources[path], true)
		for hit in array.search_all(text):
			var named_kinds := distinct(quoted.search_all(hit.get_string()))
			if named_kinds.size() > 1: found.append("%s 数组里按名字列了多种种类 %s" % [path, ",".join(PackedStringArray(named_kinds))])
		for line: String in text.split("\n"):
			var by := distinct(by_name.search_all(line))
			if by.size() > 1: found.append("%s 按名字取了多种种类 %s" % [path, ",".join(PackedStringArray(by))])
	return found

# 一个分支：[主语, 种类名, 做的事]。做的事写在本行，或缩进更深的下面几行（并成一串）；不是分支返回空。stmts 传 kept，做的事里的字符串要参与比较。
func branch(stmts: Array, i: int, branch_if: RegEx, branch_arm: RegEx) -> Dictionary:
	var line: String = stmts[i][1].strip_edges()
	var hit := branch_if.search(line)
	var subject := ""
	var kind_name := ""
	var body := ""
	if hit:
		subject = hit.get_string(1).strip_edges()
		kind_name = hit.get_string(2)
		body = hit.get_string(3).strip_edges()
	else:
		hit = branch_arm.search(line)
		if not hit: return {}
		subject = "match"
		kind_name = hit.get_string(1)
		body = hit.get_string(2).strip_edges()
	if body.is_empty():
		var j := i + 1
		while j < stmts.size() and stmts[j][2] > stmts[i][2]:
			body += stmts[j][1].strip_edges() + ";"
			j += 1
	return {"subject": subject, "kind": kind_name, "body": body}

# 别名先展开成 Kind.X：K := Binding.Kind 之后的 K.X；a := Kind.X 之后的 a。同一名字指向两种以上种类的不展开。
func expand_aliases(source: String, alt: String, keep := false) -> String:
	var text := scrub(source, keep)
	var enums := {}
	for hit in RegEx.create_from_string("(?m)^\\s*(?:static )?(?:const|var)?\\s*(\\w+)\\s*(?::=|=)\\s*(?:[A-Za-z_]\\w*\\.)*Kind\\s*$").search_all(text):
		enums[hit.get_string(1)] = true
	var values := {}
	for hit in RegEx.create_from_string("(?<![\\w.])(\\w+)\\s*(?::=|=)\\s*(?:[A-Za-z_]\\w*\\.)*Kind\\.(%s)\\b" % alt).search_all(text):
		var alias := hit.get_string(1)
		values[alias] = hit.get_string(2) if not values.has(alias) or values[alias] == hit.get_string(2) else ""
	for alias: String in enums:
		text = RegEx.create_from_string("(?<![\\w.])%s\\.(%s)\\b" % [alias, alt]).sub(text, "Kind.$1", true)
	for alias: String in values:
		if not values[alias].is_empty(): text = RegEx.create_from_string("(?<![\\w.])%s\\b" % alias).sub(text, "Kind." + values[alias], true)
	return text

# 登记的查表必须还在那个文件里，且有地方读它。
func table_problems(sources: Dictionary) -> Array[String]:
	var everything := "\n".join(PackedStringArray(sources.values().map(func(source: String): return scrub(source))))
	var found: Array[String] = []
	for path: String in TABLES:
		for id: String in TABLES[path]:
			if not RegEx.create_from_string("(?m)^(?:static )?(?:const|var) %s\\b" % id).search(sources.get(path, "").replace("\r", "")): found.append("登记的查表找不到 %s %s" % [path, id])
			elif RegEx.create_from_string("\\b%s\\b" % id).search_all(everything).size() < 2: found.append("登记的查表没有地方读 %s %s" % [path, id])
	return found

# 谓词名在产品代码里一律写字面量（双引号或单引号，须成对），这里按字面量找调用者。
# 接收者名字以 body 结尾（身体脚本里不写接收者也算）的问全身表，其余问单件表。body_inspector 的 _trait(item, kind, "名") 也问单件表。
func caller_problems(sources: Dictionary) -> Array[String]:
	var call := RegEx.create_from_string("(?:\\b([A-Za-z_]\\w*)(?:\\([^()\\n]*\\)|\\[[^\\[\\]\\n]*\\])?\\s*\\.\\s*)?(?:\\btrait_of\\(\\s*|\\bTraits\\.of\\([^\\n]*?,\\s*|\\b_trait\\([^\\n]*?,\\s*)(?:\"(\\w+)\"|'(\\w+)')\\s*\\)")
	var asked := {}
	var asked_body := {}
	var found: Array[String] = []
	for path: String in sources:
		for hit in call.search_all(scrub(sources[path], true)):
			var receiver := hit.get_string(1)
			var id := hit.get_string(2) + hit.get_string(3)
			var whole_body := receiver.to_lower().ends_with("body") or (path == BODY and receiver in ["", "self"])
			(asked_body if whole_body else asked)[id] = true
			if id not in (Traits.BODY_NAMES if whole_body else Traits.NAMES): found.append("%s 问了没登记的%s %s" % [path, "全身谓词" if whole_body else "谓词", id])
	for id: String in Traits.NAMES:
		if not asked.has(id): found.append("谓词没有调用者 " + id)
	for id: String in Traits.BODY_NAMES:
		if not asked_body.has(id): found.append("全身谓词没有调用者 " + id)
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
	check("文档缺少全身谓词 blinded" in doc_problems(doc.replace("| `blinded` |", "| blinded |")), "文档漏列全身谓词须判红")
	check("文档多出全身谓词 sighted" in doc_problems(doc.replace("| `blinded` |", "| `sighted` | 多余 |\n| `blinded` |")), "文档多列全身谓词须判红")

# 未登记的谓词名不能当 0 悄悄用掉（契约第 3 节）。守住 of() 里的那段判断。
func guard_problems(source: String) -> Array[String]:
	var body := source.replace("\r", "").get_slice("func of(", 1).get_slice("\nstatic func ", 0)
	if body.is_empty(): return ["restraint_traits.gd 里找不到 of()"]
	var found: Array[String] = []
	if not "name not in NAMES" in body: found.append("of() 须先把名字和 NAMES 比一遍")
	if not "push_error" in body: found.append("of() 对没登记的名字须 push_error，不能当 0")
	return found

# 全身谓词的登记表与 trait_of() 的分支须一致：登记了没分支、有分支没登记都判红；默认分支须 push_error 并返回 0。
func body_match_problems(names: Array, source: String) -> Array[String]:
	var body := source.replace("\r", "").get_slice("\nfunc trait_of(", 1).get_slice("\nfunc ", 0)
	var found: Array[String] = []
	if body.is_empty(): return ["找不到 func trait_of("]
	var arms: Array = RegEx.create_from_string("(?m)^\t\t\"(\\w+)\"\\s*:").search_all(scrub(body, true)).map(func(hit: RegExMatch): return hit.get_string(1))
	for id: String in names:
		if id not in arms: found.append("全身谓词 %s 登记了但 trait_of() 没有分支" % id)
	for id: String in arms:
		if id not in names: found.append("trait_of() 有分支 %s 但没登记" % id)
	if not RegEx.create_from_string("(?m)^\t\t_:\n\t\t\tpush_error\\(.*\n\t\t\treturn 0$").search(body): found.append("trait_of() 的 _ 分支须 push_error 并返回 0")
	return found

# 名单检查的反例与正例：每种写法各造一段，前者必须点名，后者不许误报。别名、三元、match 相邻分支、名字写的名单都在这里。
func check_list_detection() -> void:
	var here := PROBE
	var red := {
		"数组里列了多种种类": ["\tif item.kind in [Binding.Kind.BELT, Binding.Kind.ROPE]: pass", "\tvar a := [Kind.BELT,\n\t\tKind.ROPE]", "const CHOICES_BY_SLOT := {&\"m\": [Kind.BELT, Kind.ROPE]}",
			"\tvar a := Kind.BELT\n\tvar b := Kind.ROPE\n\tif item.kind in [a, b]: pass", "const K := Binding.Kind\nif item.kind in [K.BELT, K.ROPE]: pass", "var _a := Kind.BELT\nvar _b := Kind.ROPE\nif item.kind in [_a, _b]: pass"],
		"数组里列了多种材质": ["\tif item.family in [Family.LEATHER, Family.ROPE]: pass", "\tif item.family in [Family.LEATHER, Family.CUFF] and item.primary_family: pass", "\tif primary not in [Family.LEATHER, Family.CUFF]: pass"],
		"以多种种类为键的字典": ["const D := {Kind.BELT: 1, Kind.ROPE: 2}"],
		"match 一个分支列了多种种类": ["\t\tKind.BELT, Kind.ROPE: return 1"],
		"同一对象连比多种种类": ["\tif item.kind == Kind.BELT or item.kind == Kind.ROPE: pass", "\tif item.kind != Kind.BELT and item.kind != Kind.ROPE: pass", "\tvar r := 1 if item.kind == Kind.BELT else (2 if item.kind == Kind.ROPE else 0)"],
		"拿查表当名单": ["\tif Binding.ZIPPERS.has(item.kind): pass", "\tif item.kind in Gear.ByKind: pass"],
		"相邻分支各比一种": ["\tif kind == Kind.BELT: return 1\n\tif kind == Kind.ROPE: return 1", "\tif kind == Kind.BELT:\n\t\treturn 1\n\tif kind == Kind.ROPE:\n\t\treturn 1", "\tif kind == Kind.BELT: pass\n\telif kind == Kind.ROPE: pass", "\tmatch kind:\n\t\tKind.BELT: return 1\n\t\tKind.ROPE: return 1"],
		"数组里按名字列了多种种类": ["const NAMES := [\"BELT\", \"ROPE\"]", "\tvar n := [\"BELT\", \"ROPE\"]"],
		"按名字取了多种种类": ["\tif item.kind == Binding.Kind[\"BELT\"] or item.kind == Binding.Kind[\"ROPE\"]: pass"],
	}
	for rule: String in red:
		for snippet: String in red[rule]:
			check(list_problems({here: snippet}).any(func(message: String): return rule in message), "静态检查没有指出「%s」：%s" % [rule, snippet])
	for snippet: String in ["\tif item.kind == Kind.BELT: pass", "\tif a.kind == Kind.BELT and b.kind == Kind.ROPE: pass", "\tvar a := [Kind.BELT]",
			"\tif item.trait_of(\"tape\"): pass", "\t# [Kind.BELT, Kind.ROPE]", "\tvar s := \"[Kind.BELT, Kind.ROPE]\"", "\tif k in [Patrol.Kind.IRON, Patrol.Kind.DRONE]: pass",
			"\tif item.family == Family.ROPE: pass", "\tvar x = Gear.ByKind[item.kind]", "\tif kind == Kind.BELT: return 1\n\tif kind == Kind.ROPE: return 2",
			"\tif kind == Kind.BELT:\n\t\treturn 1\n\tif kind == Kind.ROPE:\n\t\treturn 2", "\tvar fs := [primary, Family.ROPE, Family.LEATHER]", "var a := Kind.BELT\nif item.kind == a: pass",
			"const K := Kind\nif item.kind == K.BELT: pass", "\tvar s := \"BELT\"",
			"\tif kind == Kind.BELT: return \"a\"\n\tif kind == Kind.ROPE: return \"b\"", "\tif kind == Kind.BELT:\n\t\treturn \"a\"\n\tif kind == Kind.ROPE:\n\t\treturn \"b\"",
			"\tmatch kind:\n\t\tKind.BELT: return \"a\"\n\t\tKind.ROPE: return \"b\"", "\tif not primary is int or primary not in [Family.LEATHER, Family.ROPE]: return false",
			"\treturn material not in [Family.LEATHER, Family.ROPE] or material == primary_family"]:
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
	for asked: String in ["item.trait_of(\"tapes\")", "Binding.Traits.of(rows.get(\"kind\", -1), \"tapes\")", "_trait(item, kind, \"tapes\")", "item.trait_of('tapes')", "Binding.Traits.of(rows.get('kind', -1), 'tapes')", "_trait(item, kind, 'tapes')"]:
		check(caller_problems(with_probe(sources, asked)).any(func(message: String): return message.ends_with("问了没登记的谓词 tapes")), "问了没登记的名称须判红：" + asked)
	check(not caller_problems(with_probe(sources, "item.trait_of(\"tapes')")).any(func(message: String): return message.ends_with("tapes")), "引号不成对不算字面量")
	var dropped := {}
	for path: String in sources: dropped[path] = sources[path].replace("\"metal\"", "\"weakens\"")
	check("谓词没有调用者 metal" in caller_problems(dropped), "没有调用者的谓词须判红")
	check("谓词没有调用者 metal" not in caller_problems(with_probe(dropped, "_trait(item, kind, \"metal\")")), "_trait 形态须算作调用者")
	check("谓词没有调用者 metal" not in caller_problems(with_probe(dropped, "item.trait_of('metal')")), "单引号的合法谓词须算作调用者")
	for asked: String in ["actor.body.trait_of(\"arm_grade\")", "body.trait_of(\"tape\")", "body.trait_of('sighted')"]:
		check(caller_problems(with_probe(sources, asked)).any(func(message: String): return "问了没登记的全身谓词" in message), "问全身没登记的名称须判红：" + asked)
	var mute := {}
	for path: String in sources: mute[path] = sources[path].replace("body.trait_of(\"hands_bound\")", "body.trait_of(\"feet_bound\")")
	check("全身谓词没有调用者 hands_bound" in caller_problems(mute), "没有调用者的全身谓词须判红")
	check("全身谓词没有调用者 hands_bound" not in caller_problems(with_probe(mute, "body.trait_of('hands_bound')")), "单引号的合法全身谓词须算作调用者")

# 把一句探针放进假文件，其余来源不变。
func with_probe(sources: Dictionary, asked: String) -> Dictionary:
	var extra := sources.duplicate()
	extra[PROBE] = "\tif %s: pass" % asked
	return extra

# 旧名称写成字段、局部名或按名字取值都要点名；注释、同形的谓词名字符串和带下划线的缓存不算。
# 与新谓词同名的四个，只有 get、set、call、call_deferred、set_deferred、has_method 的第一个参数与下标要点名；trait_of 问谓词、数组字面量、match 分支、资源路径不算。
func check_retired_detection() -> void:
	for snippet: String in ["\tif body.arm_grade > 0: pass", "\tvar breathless := true", "\tbody.get(\"blindfold_level\")", "\tif p.body.ankles_together: pass",
			"\tbody.get(\"hands_bound\")", "\tbody.get(&\"breathless\")", "\tbody.get('breathless')", "\tbody.set(\"feet_bound\", true)", "\tbody.set(&\"hands_bound\", true)",
			"\tbody.call(\"breathless\")", "\tbody.call_deferred(\"breathless\")", "\tbody.set_deferred(\"feet_bound\", true)", "\tbody.has_method(\"breathless\")",
			"\tbody[\"ankles_together\"]", "\tbody['hands_bound']", "\tbody[&\"breathless\"]"]:
		check(not retired_problems({PROBE: snippet}).is_empty(), "旧名称须判红：" + snippet)
	for snippet: String in ["\t# arm_grade", "\tif body.trait_of(\"breathless\"): pass", "\t_ankles_together = true", "\tvar s := \"res://breathless.svg\"",
			"\tvar names := [\"breathless\", \"hands_bound\"]", "\t\t\"breathless\": return _breathless"]:
		check(retired_problems({PROBE: snippet}).is_empty(), "旧名称检查误报：" + snippet)

func check_mouth_detection(source: Dictionary) -> void:
	for key: String in ["BIT_GAG", "LATEX_SUIT_II"]:
		var table := source.duplicate(true)
		table[key].traits.erase("mouth_bound")
		check(key + " 占嘴却没写 mouth_bound" in mouth_problems(table), "占嘴的种类漏写 mouth_bound 须判红：" + key)

# 全身谓词的取值：真实身体类上穿真实实物，逐项给期望等级；没列出的名称应为 0。
func check_body_values() -> void:
	var K := Binding.Kind
	var mouth: StringName = &"mouth"
	var cases: Array = [["什么都没戴", [], {}]]
	for level in range(1, 6): cases.append(["眼罩 %d 级" % level, [[&"eyes", K.BLINDFOLD, {"level": level}]], {"blinded": level}])
	# 口部举例表（契约第 5 节）各行，含口套另加的 8。
	for row in [["口衔", K.BIT_GAG], ["X形胶带", K.X_GAG], ["白布口塞", K.CLOTH_GAG]]:
		cases.append([row[0], [[mouth, row[1], {}]], {"mouth_bound": 20, "voice_strain": 4}])
	cases.append_array([
		["开口器", [[mouth, K.OPENER, {}]], {"mouth_bound": 50, "voice_strain": 8}],
		["普通口球", [[mouth, K.BALL_GAG, {}]], {"mouth_bound": 50, "voice_strain": 12}],
		["取出内件的口栓", [[mouth, K.MOUTH_PLUG, {"open": true}]], {"mouth_bound": 50, "voice_strain": 12}],
		["布团", [[mouth, K.CLOTH_WAD, {}]], {"mouth_bound": 50, "voice_strain": 16, "breathless": 1}],
		["马具口球", [[mouth, K.HARNESS_GAG, {}]], {"mouth_bound": 50, "voice_strain": 20}],
		["马具口球加口套", [[mouth, K.HARNESS_GAG, {}], [Binding.MUZZLE, K.MUZZLE, {}]], {"mouth_bound": 50, "voice_strain": 28, "breathless": 1}],
		["马具口球加松脱的口套", [[mouth, K.HARNESS_GAG, {}], [Binding.MUZZLE, K.MUZZLE, {"fit": 0.4}]], {"mouth_bound": 50, "voice_strain": 20}],
		["假阳具口球松脱", [[mouth, K.BALL_GAG, {"dildo": true, "fit": 0.4}]], {"mouth_bound": 75, "voice_strain": 30, "breathless": 1}],
		["带内件的口栓松脱", [[mouth, K.MOUTH_PLUG, {"fit": 0.4}]], {"mouth_bound": 75, "voice_strain": 30, "breathless": 1}],
		["假阳具口球", [[mouth, K.BALL_GAG, {"dildo": true}]], {"mouth_bound": 100, "voice_strain": 30, "breathless": 1}],
		["带内件的口栓", [[mouth, K.MOUTH_PLUG, {}]], {"mouth_bound": 100, "voice_strain": 30, "breathless": 1}],
		["马具假阳具口球", [[mouth, K.HARNESS_GAG, {"dildo": true}]], {"mouth_bound": 100, "voice_strain": 40, "breathless": 1}],
		["马具假阳具口球加口套", [[mouth, K.HARNESS_GAG, {"dildo": true}], [Binding.MUZZLE, K.MUZZLE, {}]], {"mouth_bound": 100, "voice_strain": 48, "breathless": 1}],
		["项圈紧勒", [[&"neck", K.COLLAR, {"fit": 1.0}]], {"neck_pressure": 25}],
		["项圈贴身", [[&"neck", K.COLLAR, {"fit": 0.7}]], {"neck_pressure": 10}],
		["项圈松动", [[&"neck", K.COLLAR, {"fit": 0.4}]], {}],
		["大臂带", [[&"mid_upper_arm", K.BELT, {}]], {"arm_bound": 1}],
		["小臂带", [[&"mid_forearm", K.BELT, {}]], {"arm_bound": 2}],
		["腕带", [[&"wrist", K.BELT, {}]], {"arm_bound": 2, "hands_bound": 1}],
		["腕带加小臂带", [[&"wrist", K.BELT, {}], [&"mid_forearm", K.BELT, {}]], {"arm_bound": 3, "hands_bound": 1}],
		["大腿带", [[&"mid_thigh", K.BELT, {}]], {"leg_bound": 1}],
		["小腿带", [[&"mid_calf", K.BELT, {}]], {"leg_bound": 2}],
		["踝带", [[&"ankle", K.BELT, {}]], {"feet_bound": 1, "ankles_together": 1}],
		["脚趾铐", [[&"toes", K.TOE_CUFFS, {}]], {"feet_bound": 1}],
		["大腿带加踝带", [[&"mid_thigh", K.BELT, {}], [&"ankle", K.BELT, {}]], {"leg_bound": 1, "feet_bound": 1, "ankles_together": 1}],
		["大腿带、小腿带加脚趾铐", [[&"mid_thigh", K.BELT, {}], [&"mid_calf", K.BELT, {}], [&"toes", K.TOE_CUFFS, {}]], {"leg_bound": 3, "feet_bound": 1}],
		["短链脚镣", [[&"ankle", K.SHORT_ANKLE_SHACKLES, {}]], {"leg_bound": 2}],
		["未勒紧的皮革踝铐", [[&"ankle", K.LEATHER_ANKLE_CUFFS, {"fit": 1.0}]], {"leg_bound": 2}],
		["勒紧的皮革踝铐", [[&"ankle", K.LEATHER_ANKLE_CUFFS, {"fit": 1.5}]], {"leg_bound": 2, "feet_bound": 1, "ankles_together": 1}],
		["Ⅱ型全身衣", [[Binding.SUIT_FRONT, K.LATEX_SUIT_II, {}]], {"arm_bound": 3, "leg_bound": 3, "hands_bound": 1, "feet_bound": 1, "ankles_together": 1, "mouth_bound": 100, "voice_strain": 40, "breathless": 1}],
	])
	for row: Array in cases:
		var body := Body.new()
		root.add_child(body)
		for piece: Array in row[1]:
			var options: Dictionary = piece[2]
			var item := Binding.new(piece[1], options.get("level", body.binding_at(mouth).level if piece[1] == K.MUZZLE else 0))
			item.dildo_gag = options.get("dildo", false)
			if options.has("fit"): item.set_fit(options.fit)
			check(body.commit_binding(piece[0], item), row[0] + "：穿不上")
			if options.get("open", false): body.remove_binding(Binding.PLUG_CORE)
		check_levels(body, row[0], row[2])
		# 变身期间全部归零，解除后回到原值。
		body.miracle_rank = 1
		body.settle_equipment()
		check_levels(body, row[0] + "（变身中）", {})
		body.miracle_rank = 0
		body.settle_equipment()
		check_levels(body, row[0] + "（解除变身）", row[2])
		body.free()

func check_levels(body: Body, label: String, expected: Dictionary) -> void:
	for id: String in Traits.BODY_NAMES:
		var got := body.trait_of(id)
		check(got == expected.get(id, 0), "%s 的全身 %s 应为 %d，实际 %d" % [label, id, expected.get(id, 0), got])

func check_worth_detection(source: Dictionary) -> void:
	var table := source.duplicate(true)
	table.BELT.traits.erase("escape_worth")
	check("BELT 没写 escape_worth" in worth_problems(table), "漏写 escape_worth 须判红")
	table.PLUG_CORE.traits.escape_worth = 100
	check("PLUG_CORE 不该写 escape_worth" in worth_problems(table), "口栓内件重复计分须判红")

# 守门本身也要能红：去掉 push_error 就抓不住了。
func check_guard_detection(entry: String) -> void:
	check(not guard_problems(entry.replace("push_error(", "print(")).is_empty(), "of() 去掉 push_error 须判红")

# 全身谓词的登记表与 trait_of() 的分支对不上、默认分支不报错，都要点名。
func check_body_match_detection(body: String) -> void:
	var names: Array = Traits.BODY_NAMES
	check(body_match_problems(names, body).is_empty(), "全身登记与分支一致时不许判红")
	check(body_match_problems(names + ["sighted"], body).any(func(message: String): return "sighted" in message), "登记了没有分支的全身谓词须判红")
	check(body_match_problems(names.filter(func(id: String): return id != "blinded"), body).any(func(message: String): return "blinded" in message), "有分支却没登记的全身谓词须判红")
	check(body_match_problems(names, body.replace("\t\t\"blinded\": return _blinded", "\t\t\"sighted\": return 0\n\t\t\"blinded\": return _blinded")).any(func(message: String): return "sighted" in message), "多出分支须判红")
	check(body_match_problems(names, body.replace("push_error(\"Unknown body trait: \" + id)", "print(\"Unknown body trait: \" + id)")).any(func(message: String): return "push_error" in message), "默认分支去掉 push_error 须判红")

# 游戏读到的行须与文件相同。读不到的种类只报它自己，不再逐条往下比。
func check_entry(table: Dictionary) -> void:
	for key: String in Binding.Kind:
		var loaded := Traits.row(Binding.Kind[key])
		check(not loaded.is_empty(), key + " 读不到表")
		if not loaded.is_empty(): check_row(key, table[key], loaded)

# 一行读出来之后逐条规则检查；每条规则一个方法。
func check_row(key: String, row: Dictionary, loaded: Dictionary) -> void:
	var kind: int = Binding.Kind[key]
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

# 随状态变的五个名称（docs/spec/restraints.md「随状态变的名称」）：每条取一个状态，与文档写的规则比；数值依表的部分用表值。
func check_state_names() -> void:
	var plug := Binding.new(Binding.Kind.MOUTH_PLUG)
	var suit := Binding.new(Binding.Kind.LATEX_SUIT_II)
	var ball := Binding.new(Binding.Kind.BALL_GAG)
	var harness := Binding.new(Binding.Kind.HARNESS_GAG)
	var cuffs := Binding.new(Binding.Kind.HANDCUFFS)
	var rope := Binding.new(Binding.Kind.ROPE)
	# deep_gag：假阳具款为 1；塞芯掉了为 0。
	plug.dildo_gag = true
	check(plug.trait_of("deep_gag") == 1, "假阳具款的 deep_gag 应为 1")
	plug.dildo_gag = false
	plug.plug_open = true
	check(plug.trait_of("deep_gag") == 0, "塞芯掉了的 deep_gag 应为 0")
	plug.plug_open = false
	check(plug.trait_of("deep_gag") == Traits.of(Binding.Kind.MOUTH_PLUG, "deep_gag"), "塞好时 deep_gag 应为表值")
	# mouth_bound：深款有任一轨松脱为 75，否则 100；Ⅱ型恒为表值；非深款为表值。
	plug.slip_durability = plug.original_durability
	plug.set_fit(1.0)
	check(plug.trait_of("mouth_bound") == 100, "深款未松脱的 mouth_bound 应为 100")
	plug.set_fit(0.5)
	plug.slip_durability = plug.original_durability # 滑脱那一轨放回紧的，只剩拉扯一轨决定结果；否则滑脱松了会掩盖拉扯的边界。
	check(plug.trait_of("mouth_bound") == 75, "拉扯松脱（恰为一半）的 mouth_bound 应为 75")
	plug.set_fit(1.0)
	plug.slip_durability = plug.original_durability * 0.4
	check(plug.trait_of("mouth_bound") == 75, "脱滑松脱的 mouth_bound 应为 75")
	suit.durability = 0.0
	check(suit.trait_of("mouth_bound") == Traits.of(Binding.Kind.LATEX_SUIT_II, "mouth_bound"), "Ⅱ型松脱也恒为表值")
	check(ball.trait_of("mouth_bound") == Traits.of(Binding.Kind.BALL_GAG, "mouth_bound"), "非深款的 mouth_bound 为表值")
	# voice_strain：深款至少 30，马具口球（深款）40；其余为表值。
	check(plug.trait_of("voice_strain") == 30, "深款 voice_strain 至少 30")
	check(suit.trait_of("voice_strain") == Traits.of(Binding.Kind.LATEX_SUIT_II, "voice_strain"), "Ⅱ型 voice_strain 为表值")
	harness.dildo_gag = true
	check(harness.trait_of("voice_strain") == 40, "马具口球深款 voice_strain 应为 40")
	harness.dildo_gag = false
	check(harness.trait_of("voice_strain") == Traits.of(Binding.Kind.HARNESS_GAG, "voice_strain"), "马具口球浅款为表值")
	check(ball.trait_of("voice_strain") == Traits.of(Binding.Kind.BALL_GAG, "voice_strain"), "非深款 voice_strain 为表值")
	# catch_edge：上着锁时至少为 1。取表值为 0 的手铐：腰带表值已是 1，分不出上锁与否。
	cuffs.has_lock = false
	check(cuffs.trait_of("catch_edge") == Traits.of(Binding.Kind.HANDCUFFS, "catch_edge"), "未上锁的 catch_edge 为表值")
	cuffs.has_lock = true
	check(cuffs.trait_of("catch_edge") == maxi(Traits.of(Binding.Kind.HANDCUFFS, "catch_edge"), 1), "上锁后 catch_edge 至少为 1")
	# slip_track：胸绳和带上臂束带的实物为 0。
	rope.is_chest_rope = true
	check(rope.trait_of("slip_track") == 0, "胸绳的 slip_track 应为 0")
	rope.is_chest_rope = false
	rope.upper_band = true
	check(rope.trait_of("slip_track") == 0, "带上臂束带的 slip_track 应为 0")
	rope.upper_band = false
	check(rope.trait_of("slip_track") == Traits.of(Binding.Kind.ROPE, "slip_track"), "其余状态下 slip_track 为表值")

# 收尾只有一条路：身体脚本之外不得调它的 _ 方法、替它发汇总信号、或静音它。
# 按名字认，不猜接收者；只有直接写的 set_block_signals 别的节点也在用，才看接收者是不是身体。
func funnel_problems(sources: Dictionary) -> Array[String]:
	var declared := RegEx.create_from_string("(?m)^(?:(?:static )?func (_\\w+)|var (_(?:%s))\\b)" % "|".join(PackedStringArray(Traits.BODY_NAMES))).search_all(FileAccess.get_file_as_string(BODY))
	var own := "|".join(PackedStringArray(declared.map(func(hit: RegExMatch): return hit.get_string(1) + hit.get_string(2))))
	var private := RegEx.create_from_string("(?<!\\bself|\\bsuper)\\.\\s*(?:%s)\\b|[\"'](?:%s)[\"']" % [own, own])
	# 汇总信号名只许拿来接线；取出来、按字符串发都算。
	var emit := RegEx.create_from_string("\\b(?:equipment|durability)_changed\\b(?!\\s*\\.\\s*(?:dis)?connect\\b)")
	# 别名：类型写成 Body 的变量与参数，或从 body／.body／BodyParts 节点取来的变量。
	var alias := RegEx.create_from_string("(?m)\\b(\\w+)\\s*:\\s*(?:[A-Za-z_]\\w*\\.)*Body\\b|\\bvar\\s+(\\w+)\\s*(?::=|=)\\s*(?:(?:[\\w.]+\\.)?body\\b(?![.(\\[])|[^\\n]*BodyParts[\"')]*\\s*$)")
	var found: Array[String] = []
	for path: String in sources:
		if path == BODY: continue
		var text := scrub(sources[path], true)
		var strings := RegEx.create_from_string("\"(?:\\\\.|[^\"\\\\\\n])*\"|'(?:\\\\.|[^'\\\\\\n])*'").search_all(text)
		var names := {"\\w*[Bb]ody": true, "BodyParts[\"')]*": true}
		for hit in alias.search_all(text):
			names[hit.get_string(1) if hit.get_string(1) else hit.get_string(2)] = true
		var mute := RegEx.create_from_string("(?<!\\w)(?:%s)\\s*\\.\\s*set_block_signals\\b|[\"']set_block_signals[\"']" % "|".join(PackedStringArray(names.keys())))
		for rule in [["用身体的私有成员", private], ["对身体发汇总信号", emit], ["静音身体", mute]]:
			for hit in rule[1].search_all(text):
				# 落在一句更长的字符串里的只是文字；字符串就是这个名字的，是按名字调用。
				if strings.any(func(span: RegExMatch): return span.get_start() < hit.get_start() and hit.get_end() < span.get_end() and span.get_string().length() > hit.get_string().length() + 2): continue
				found.append("%s:%d %s %s" % [path, text.left(hit.get_start()).count("\n") + 1, rule[0], hit.get_string().strip_edges()])
	return found

# 每条规则一组反例，外加不许误报的写法。
func check_funnel_detection() -> void:
	var here := PROBE
	var red := {
		"用身体的私有成员": ["\tbody._blinded = 5", "\tif actor.body._leg_bound == 3: pass", "\tbody._recompute_equipment()", "\tactor.body._wear_new(&\"a\", item)", "\tif p.body._summary(): pass", "\t$\"Player/BodyParts\"._summary()",
			"\tvar b := actor.body\n\tb._summary()", "func f(worn: Body) -> void:\n\tworn._summary()", "\tvar parts = get_node(\"Player/BodyParts\")\n\tparts._summary()",
			"\tbody.call(\"_summary\")", "\tbody.call('_summary')", "\tbody.call_deferred(\"_summary\")", "\tbell.connect(body._summary.bind())",
			"\tvar alias = body\n\talias._summary()", "\tCallable(body, \"_summary\").call()"],
		"对身体发汇总信号": ["\tbody.equipment_changed.emit()", "\tactor.body.durability_changed.emit()", "\tbody.emit_signal(\"equipment_changed\")",
			"\tvar alias = actor.body\n\talias.equipment_changed.emit()", "\tbody.emit_signal(&\"durability_changed\")", "\tbody.emit_signal('equipment_changed')",
			"\tvar alias = body.durability_changed\n\talias.emit()", "\tbody.call(\"emit_signal\", \"equipment_changed\")",
			"\tCallable(body, \"emit_signal\").call(\"durability_changed\")"],
		"静音身体": ["\tactor.body.set_block_signals(true)", "\tvar b = stage.player.body\n\tb.set_block_signals(true)",
			"\tvar alias = body\n\talias.set_block_signals(true)", "\tbody.call(\"set_block_signals\", true)", "\tbody.call('set_block_signals', true)",
			"\tCallable(body, \"set_block_signals\").call(true)", "func f(worn: Body) -> void:\n\tworn.set_block_signals(true)",
			"\tvar parts = get_node(\"Player/BodyParts\")\n\tparts.set_block_signals(true)"],
	}
	for rule: String in red:
		for snippet: String in red[rule]:
			check(funnel_problems({here: snippet}).any(func(message: String): return rule in message), "收尾检查没有指出「%s」：%s" % [rule, snippet])
	for snippet: String in ["\tbody.settle_equipment()", "\tfor item in body._worn.values(): pass", "\t# body._summary()", "\tvar s := \"body._summary()\"",
			"\tbody.equipment_changed.connect(_labels)", "\tbody.equipment_changed.disconnect(_labels)", "\tvar s := 'body._summary()'",
			"\tp.set_block_signals(true)", "\tp.pleasure.set_block_signals(true)", "\tvar n = actor.body.binding_at(&\"a\")\n\tn._reset()",
			"\tinspector._refresh_equipment()", "\tself._summary()"]:
		check(funnel_problems({here: snippet}).is_empty(), "收尾检查误报：" + snippet)
	check(funnel_problems({BODY: "\tequipment_changed.emit()"}).is_empty(), "身体脚本自己发信号不该判红")

func run() -> void:
	var source := FileAccess.get_file_as_string(Traits.PATH)
	var table = JSON.parse_string(source)
	var doc := FileAccess.get_file_as_string(DOC)
	var entry := FileAccess.get_file_as_string(ENTRY)
	var found := problems(table) + doc_problems(doc) + guard_problems(entry)
	if table is Dictionary: found += RoomsCheck.repeats(source)
	var sources := product_sources()
	found += body_match_problems(Traits.BODY_NAMES, FileAccess.get_file_as_string(BODY))
	for message in list_problems(sources) + table_problems(sources) + caller_problems(sources) + funnel_problems(sources) + retired_problems(sources): check(false, message)
	check_retired_detection()
	check_funnel_detection()
	check_list_detection()
	check_registry_detection(sources)
	check_caller_detection(sources)
	if found.is_empty():
		found += worth_problems(table)
		found += lock_problems(table)
		found += mouth_problems(table)
	for message in found: check(false, message)
	if found.is_empty():
		check_worth_detection(table)
		check_table_detection(table)
		check_doc_detection(doc)
		check_guard_detection(entry)
		check_body_match_detection(FileAccess.get_file_as_string(BODY))
		check_entry(table)
		check_state_names()
		check_mouth_detection(table)
		check_body_values()
	print("Restraints: %d kinds, %d failures" % [table.size() if table is Dictionary else 0, failures])
	quit(1 if failures else 0)
