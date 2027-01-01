extends RefCounted

const CASUAL := &"skin_casual"
const SWIM := &"skin_swim"
const OFFICE := &"skin_office"
const IRON := &"skin_iron"
const DEFECT := &"skin_defect"
const HAT := &"skin_hat"
const NUDE_TONE := &"skin_fabric"
const ART := "res://factory/art/skins/"
const LIST := {
	CASUAL: {"name":"绯结假日","slot":"home","card":ART+"casual.webp","pose":"res://pixel_top/residence/casual.png"},
	SWIM: {"name":"晴蓝水畔","slot":"home","card":ART+"swim.webp","pose":ART+"poolside.png"},
	OFFICE: {"name":"午后例会","slot":"home","card":ART+"office.webp","pose":ART+"office.png"},
	IRON: {"name":"娘化铁男","slot":"iron","card":ART+"iron.webp"},
	DEFECT: {"name":"故障机器人","slot":"iron","card":ART+"defect.webp"},
	HAT: {"name":"圣诞帽","slot":"hat","card":ART+"hat.png"},
	NUDE_TONE: {"name":"肉丝连体衣","slot":"fabric","card":"res://factory/art/skin/hero_unbound.png"},
}

# Device preference. Never grant permanent ownership for a mode loan.
static var healthy := false

static func available(id: StringName) -> bool:
	return not healthy or LIST[id].slot != "fabric"

static func owns(data: Dictionary, id: StringName) -> bool:
	if id == HAT: return data.get("santa_hat",0) != 0
	return id in data.get("skins",[])

static func remaining(data: Dictionary) -> Array:
	return LIST.keys().filter(func(id): return available(id) and not owns(data,id))

static func counters(data: Dictionary) -> Dictionary:
	return data.get("skin_pool",{"draws":0,"four":0,"five":0,"tape_due":false})

static func target(pool: Dictionary) -> StringName:
	var id: StringName = pool.get("up",&"")
	return id if id != &"" and available(id) else &""

static func roll(pool: Dictionary, candidates: Array, rng: RandomNumberGenerator) -> StringName:
	var id := target(pool)
	if id not in candidates:
		return candidates[rng.randi_range(0,candidates.size()-1)]
	if candidates.size() == 1 or pool.get("up_due",false) or rng.randi_range(0,1) == 0:
		pool.erase("up")
		pool.erase("up_due")
		return id
	# A miss is uniform over the other skins only.
	pool.up_due = true
	var others := candidates.duplicate()
	others.erase(id)
	return others[rng.randi_range(0,others.size()-1)]

static func valid(data: Dictionary) -> bool:
	if not data.get("skins",[]) is Array or not data.get("skin_pool",{}) is Dictionary: return false
	var seen := {}
	for id in data.get("skins",[]):
		if not id is StringName or not LIST.has(id) or id == HAT or seen.has(id): return false
		seen[id] = true
	var pool := counters(data)
	if not pool.get("up_due",false) is bool: return false
	# A device may temporarily hide a selected skin without invalidating the save.
	if pool.has("up") and (not pool.up is StringName or not LIST.has(pool.up) or owns(data,pool.up)): return false
	for key in ["four","five","draws"]:
		if not pool.get(key) is int or pool[key] < 0: return false
	return pool.five <= 89 and pool.get("tape_due") is bool
