extends RefCounted

# 拘束具的固定数据和谓词只在 restraints.json，这里读。字段见 docs/spec/restraints.md。
# restraint.gd 引用本文件，所以这里不在常量里 preload 它，第一次读表时才 load。
const TableData := preload("res://factory/table_data.gd")
const PATH := "res://player/restraints.json"
# 已登记的谓词。表里和代码里只能用这些名字。
const NAMES: Array[String] = ["lockable", "special_lock"]

static var _rows := {}

# 按 Kind 取一行，只读；没有这一种时是空字典。family 已换成 Family 的值，gear 已换成资源。
static func row(kind: int) -> Dictionary:
	if _rows.is_empty(): _rows = _load()
	return _rows.get(kind, {})

# 谓词等级，没写是 0。
static func of(kind: int, name: String) -> int:
	if name not in NAMES:
		push_error("Unknown restraint trait: " + name)
		return 0
	return row(kind).get("traits", {}).get(name, 0)

static func _load() -> Dictionary:
	var binding: Script = load("res://player/restraint.gd")
	var table := TableData.read(PATH)
	var rows := {}
	for key: String in table:
		var entry: Dictionary = table[key].duplicate()
		entry.family = binding.Family[entry.family.to_upper()]
		if entry.has("gear"): entry.gear = load("res://items/%s.tres" % entry.gear)
		entry.make_read_only()
		rows[binding.Kind[key]] = entry
	return rows
