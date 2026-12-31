extends RefCounted

# Runs from 0.03 and 0.04 saved ordered item references but no initial
# stock. Only their first load replays these immutable draw inputs.
const FIRST_LAYOUT := 20
const SPRING_LAYOUT := 21
const CREVICE_LAYOUT := 22
const MEDIA_LAYOUT := 23
const Catalog := preload("res://items/catalog.gd")
const VIDEO_END := 12
const MEDIA_END := 35
const TOOL_START := 84
const ODDS := [[69,30,1],[57,40,3],[35,55,10]]
const PLACEMENT_WEIGHTS := [[80,19,1],[57,40,3],[35,55,10]]
const COMMON_MEDIA := [[0,1000,1500],[20,800,1200],[40,500,800],[70,0,0]]
const RECORDINGS := [
	[&"home",&"swift",&"eye",&"sense",&"reserve",&"breath",&"blade",&"power",&"plumber",&"bolt_mastery"],
	[&"affinity",&"current",&"focus",&"stride",&"patience",&"wave",&"balance",&"projection"],
	[&"toes",&"endurance",&"lucid",&"pyramid",&"contortion",&"luck",&"speaker",&"ecstasy",&"firearms"],
]
const NO_CARD := ["员工休息室"]
const ROOM_STOCK := {
	"旧工具间":Vector3i(5,5,55),
	"监控室":Vector3i(40,25,0),
	"档案室":Vector3i(15,70,0),
	"零件库":Vector3i(5,10,50),
	"机体装配间":Vector3i(8,22,35),
	"束具加工间":Vector3i(5,20,45),
	"试制间":Vector3i(12,35,20),
	"机体测试间":Vector3i(20,40,5),
	"整机测试间":Vector3i(20,40,5),
	"退件库":Vector3i(5,40,15),
	"暂存间":Vector3i(5,30,15),
	"发货间":Vector3i(5,40,15),
	"清洁杂物间":Vector3i(4,6,55),
	"包装杂物间":Vector3i(5,35,20),
	"员工休息室":Vector3i(35,0,10),
	"旧件间":Vector3i(5,20,40),
}
const TOOLS := {
	"旧工具间":[[&"saw", &"wire"], [&"knife", &"spring"], [&"picks"]],
	"监控室":[[&"scissors"], [&"knife"], [&"picks"]],
	"档案室":[[&"scissors"], [&"knife"], [&"picks"]],
	"零件库":[[&"wire", &"oil_pack"], [&"knife", &"spring"], [&"picks"]],
	"机体装配间":[[&"saw", &"oil_pack"], [&"knife", &"oil", &"spring"], [&"picks"]],
	"束具加工间":[[&"scissors"], [&"oil", &"spring"], [&"shears"]],
	"试制间":[[&"scissors"], [&"oil", &"spring"], [&"shears", &"picks"]],
	"机体测试间":[[&"wire"], [&"oil"], [&"picks"]],
	"整机测试间":[[&"wire"], [&"oil"], [&"picks"]],
	"退件库":[[&"saw", &"wire"], [&"knife", &"spring"], [&"picks"]],
	"暂存间":[[&"scissors", &"oil_pack"], [&"knife"], [&"shears"]],
	"发货间":[[&"scissors"], [&"knife"], [&"shears"]],
	"清洁杂物间":[[&"oil_pack"], [&"oil", &"spring"], [&"picks"]],
	"包装杂物间":[[&"scissors"], [&"knife"], [&"shears"]],
	"员工休息室":[[&"scissors"], [&"knife"], [&"shears"]],
	"旧件间":[[&"saw", &"wire"], [&"knife", &"spring"], [&"picks"]],
}
const PAPERS := {
	"旧工具间":[[&"shift"], [&"service"], [&"overhaul"]],
	"监控室":[[&"shift"], [&"service"], [&"overhaul"]],
	"档案室":[[&"packing", &"returns", &"work_order", &"test_order", &"shift"], [&"test", &"inspection", &"ledger", &"service"], [&"drone", &"latch", &"shipping", &"overhaul"]],
	"零件库":[[&"work_order"], [&"ledger"], [&"overhaul"]],
	"机体装配间":[[&"work_order"], [&"service"], [&"drone"]],
	"束具加工间":[[&"work_order"], [&"inspection"], [&"latch"]],
	"试制间":[[&"work_order"], [&"inspection"], [&"latch"]],
	"机体测试间":[[&"test_order"], [&"test"], [&"drone"]],
	"整机测试间":[[&"test_order"], [&"test"], [&"drone"]],
	"退件库":[[&"returns"], [&"ledger"], [&"shipping"]],
	"暂存间":[[&"packing"], [&"ledger"], [&"shipping"]],
	"发货间":[[&"packing"], [&"ledger"], [&"shipping"]],
	"清洁杂物间":[[&"shift"], [&"service"], [&"overhaul"]],
	"包装杂物间":[[&"packing"], [&"ledger"], [&"shipping"]],
	"旧件间":[[&"returns"], [&"ledger"], [&"overhaul"]],
}

# Only the original pickup on the old workbench moved. A dropped or thrown needle stays put.
static func move_bench_needle(items: Dictionary, old_home: Vector2, new_home: Vector2) -> void:
	for drop in items.ground:
		if drop.size() != 2 or not drop[1].is_equal_approx(old_home): continue
		var record: Array = items.records[drop[0]-1]
		if record.size() > 10 and record[10].get("needle",false):
			drop[1] = new_home
			return

var layout: int
var TAPES: Array

func _init(revision: int) -> void:
	layout = revision
	TAPES = RECORDINGS.duplicate()
	if layout < CREVICE_LAYOUT:
		TAPES[0] = RECORDINGS[0].slice(0,-1) # Before bolt mastery.

func local(kind: String, room: String, rarity: int) -> Array:
	var groups: Array = (PAPERS if kind == "paper" else TOOLS).get(room, [])
	var pool: Array = [] if groups.is_empty() else groups[rarity-1]
	if layout < SPRING_LAYOUT and kind == "tool" and rarity == 2:
		pool = pool.filter(func(id): return id != &"spring")
		if pool.is_empty(): return [&"knife", &"oil"]
	return pool

# Legacy inventories are reconstructed from the original draws, including danger above 100.
func rarity_rates(tier: int, lucky: bool, alert: int, score: int) -> Vector2i:
	var odds: Array = ODDS[tier-1]
	var steps := floori(maxi(0,score)/5.0)
	var rare: int = odds[2]*100 + 2*clampi(alert,0,100) + (500 if lucky else 0) + steps*150
	for threshold in [4,8,12,16,20]:
		rare += maxi(0,steps-threshold)*50
	rare = mini(5000,rare)
	var uncommon := clampi(odds[1]*100 + 4*clampi(alert,0,100) + steps*300,3000,8000-rare)
	return Vector2i(uncommon,rare)

func common_media(alert: int) -> Vector2:
	return Catalog.common_media(alert, COMMON_MEDIA) if layout >= MEDIA_LAYOUT else Vector2.ZERO

func weights(_list: Array) -> Array:
	# Empty weights select the equal-weight path, preserving RNG calls.
	return []

func general_at(rarity: int, offset: int) -> StringName:
	if offset < 0: return &""
	if rarity == 2 and offset < 39: return &"capsule" if offset < 22 else &"binding_key"
	if rarity == 3 and offset < 24: return &"orb" if offset < 12 else &"dagger"
	return &""

func once(id: StringName) -> bool:
	return id in [&"orb", &"dagger"]

# Their scenery continued the stream that had just stocked the boxes. Return the seed that puts the shared
# generator at that point, so the run can be saved again with a scene seed.
static func continued_seed(run_seed: int) -> int:
	var next := [randi(), randi(), randi(), randi()]
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed
	for i in 1000000:
		var state := rng.state
		if rng.randi() != next[0]: continue
		var resume := rng.state
		if next.slice(1).all(func(value): return rng.randi() == value): return _seed_for(state)
		rng.state = resume
	push_error("Lost the random stream of an old save")
	return run_seed

# Seeding maps a seed to state = seed * step + origin, modulo 2^64. Invert it.
static func _seed_for(state: int) -> int:
	var rng := RandomNumberGenerator.new()
	rng.seed = 0
	var origin := rng.state
	rng.seed = 1
	var step := rng.state - origin
	var inverse := step
	for i in 5: inverse *= 2 - step * inverse
	return (state - origin) * inverse
