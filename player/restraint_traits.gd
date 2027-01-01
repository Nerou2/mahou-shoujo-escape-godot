extends RefCounted

# 拘束具的固定数据和谓词只在 restraints.json，这里读。字段见 docs/spec/restraints.md。
# restraint.gd 引用本文件，所以这里不在常量里 preload 它，第一次读表时才 load。
const TableData := preload("res://factory/table_data.gd")
const PATH := "res://player/restraints.json"
# 已登记的谓词。表里和代码里只能用这些名字。
const NAMES: Array[String] = [
	"abrades", "accessory", "any_material", "ball", "catch_edge", "crotch", "deep_gag", "egg_slot",
	"escape_worth", "fixed_grade", "full_suit", "graded_name", "hand_fastening", "hobbles", "inserted",
	"insert_pulse", "pulse_sensitivity", "insert_pull", "pull_sensitivity",
	"jacket", "k9", "k9_paw", "keeps_mouth", "key_only", "lockable", "metal", "motor", "mouth_bound",
	"mouth_piece", "head_harness", "plug_socket", "nipple_ring", "no_struggle", "plain_tie", "prayer_sleeve", "pull_out", "pull_ring",
	"release_gain", "self_locking", "sleeve", "slip_track", "special_lock", "stays_on", "tape",
	"under_muzzle", "upgradable", "voice_strain", "weakens", "zipper"]
# 全身谓词：按整套穿戴和状态算出，问 body.trait_of()。和单件的 NAMES 各管各的。
const BODY_NAMES: Array[String] = [
	"ankles_together", "arm_bound", "blinded", "breathless", "feet_bound", "hands_bound",
	"leg_bound", "mouth_bound", "neck_pressure", "voice_strain"]
# 查空用的共享空表。trait_of() 每帧都问，这条路径上不新建字典。
const NONE := {}

static var _rows := {}

# 按 Kind 取一行，只读；没有这一种时是空字典。family 已换成 Family 的值，gear 已换成资源。
static func row(kind: int) -> Dictionary:
	if _rows.is_empty(): _rows = _load()
	return _rows.get(kind, NONE)

# 谓词等级，没写是 0。
static func of(kind: int, name: String) -> int:
	if name not in NAMES:
		push_error("Unknown restraint trait: " + name)
		return 0
	return row(kind).get("traits", NONE).get(name, 0)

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
