extends RefCounted

const Progress := preload("res://player/escape_progress.gd")
const Skills := Progress.Skills
var progress: Progress
var extra_slots := 0
var extra_spell_slots := 0
var skill_revision := 0
var skills := {}:
	set(value):
		skills = value
		skill_revision += 1
# Only explicit lower ranks are pinned. Unpinned skills follow newly earned ranks.
var rank_choices := {}

func chosen_rank(id: StringName) -> int:
	return rank_choices.get(id, progress.skill_level(id))

func choose_rank(id: StringName, rank: int) -> bool:
	if not Skills.NAMES.has(id): return false
	var learned := progress.skill_level(id)
	if rank < 1 or rank > learned: return false
	if rank == learned: rank_choices.erase(id)
	else: rank_choices[id] = rank
	if skills.has(id): skills[id] = rank
	return true

func skill(id: StringName) -> int:
	if id == &"miracle": return chosen_rank(id)
	if id == &"firearms" and missing_gun_slots(): return 0
	return skills.get(id,0)

func capacity() -> int:
	return Skills.BASE_SLOTS + extra_slots

func set_skill(id: StringName, on: bool) -> bool:
	if id == &"miracle": return false
	if not on:
		if skills.erase(id): skill_revision += 1
		return true
	var level := chosen_rank(id)
	if not level or not Skills.NAMES.has(id) or skills.has(id) or Skills.cost(skills)+Skills.COST[id] > capacity(): return false
	skills[id] = level
	skill_revision += 1
	if id == &"firearms": trim_spells()
	return true

func can_adjust_slots(delta: int) -> bool:
	var next := extra_slots + delta
	return next >= 0 and next <= Skills.MAX_EXTRA and delta <= remaining() and Skills.BASE_SLOTS + next >= Skills.cost(skills)

func adjust_slots(delta: int) -> bool:
	if not can_adjust_slots(delta): return false
	extra_slots += delta
	return true
const SENSITIVE_SITES := {&"nipples": "乳头", &"vagina": "小穴", &"anus": "后庭", &"thigh_root": "腿根", &"sole": "足底"}
const SENSITIVITY_CAP := 10
const EXCHANGE_CAP := 5
var exchanged := 0
const MUSCLE := preload("res://player/muscle_spell.tres")
const DECOY := preload("res://player/decoy_spell.tres")
const INVISIBLE := preload("res://player/invisible_spell.tres")
const CALM := preload("res://player/calm_spell.tres")
const REMOTE := preload("res://player/remote_spell.tres")
const BURST := preload("res://player/burst_spell.tres")
const BLADE := preload("res://player/blade_spell.tres")
const TELEPORT := preload("res://player/teleport_spell.tres")
const DAZZLE := preload("res://player/dazzle_spell.tres")
const BLINK := preload("res://player/blink_spell.tres")
const OPTIONS := [MUSCLE, DECOY, INVISIBLE, CALM, REMOTE, BURST, BLADE, TELEPORT, DAZZLE, BLINK]
const KNIFE_HINT := "召唤一把可切割 %d 次的小刀。最多同时拥有两把，收押时消失。"
const HINTS := [
	"下 3 次挣扎时，力量和灵巧各 +2。",
	"替身留在原地 90 秒。敌人同时看见你和替身时，优先追踪较近的目标。",
	"隐身 15 秒，期间可穿过敌人。",
	"10 秒内，快感降至施法时的 20%，期间不会增加。",
	"替换开锁术。可打开视野内的房门锁和身上的拘束具锁。",
	"引爆目标位置，伤害附近的敌人。",
	KNIFE_HINT % 2,
	"随机传送到基地内的房间或走廊。",
	"瞬发。1 米内无遮挡的敌人依次眩晕 3 秒、1.5 秒、0.5 秒，随后免疫。15 秒未命中后重置。",
	"瞬移至 1.5 米内的空地，可穿墙。"
]
static var storage_path := Progress.profile_prefix + "talents.cfg"
const NAMES := ["力量", "灵巧", "法力"]
const NOTES := [
	"提高近战和挣扎伤害，加快体力恢复。",
	"更早滑脱，换姿更快，更不容易摔倒。",
	"每点加 1 个法术栏，加快咏唱。空间背包初始 1 格。"
]
const TRAITS := ["独力起身", "强力挣脱", "巧手", "稳步", "空间背包与瞬发", "精通咏唱"]
const MANA_PER_TRAIT := 1.5
const DETAILS := [
	"没穿高跟鞋时，仰躺也能直接起身。腿部拘束等级越高，消耗的体力越多。",
	"挣扎造成的伤害提高 50%。",
	"撬锁工具的耐久上限 +1。仰躺时手能碰到脚掌和脚趾，日式后缚和后手观音缚除外。",
	"基础移速 +20%。摔倒上限固定为 200，不受快感影响。仰躺时手还能碰到脚踝。",
	"空间背包 +1 格。每 5 秒回 %.1f 点魔力。魔法弹点按瞬发，长按蓄力。",
	"施法成功率 +30 个百分点，咏唱时间 −20%%。空间背包 +1 格，每 5 秒额外回 %.1f 点魔力。"
]
var points := Vector3i.ZERO
var _original_points := Vector3i(-1, -1, -1)

# 只在本局第一次编辑时记下原值，后续保存始终使用这份配置。
func saved_points() -> Vector3i:
	return points if _original_points.x < 0 else _original_points

func set_run_points(value: Vector3i) -> void:
	if not preload("res://factory/build_mode.gd").allows_panel(): return
	_original_points = saved_points()
	points = value
	if points == _original_points: _original_points = Vector3i(-1, -1, -1)

var sensitivity: Dictionary[StringName, int] = {}
var loadout: Array[Resource] = []

func spell_cost(spell: Resource) -> int:
	return spell.mana_cost * (2 if spell == BLADE and skill(&"blade") >= 3 else 1)

func spell_hint(spell: Resource) -> String:
	if spell == DECOY and skill(&"projection"):
		var hint := "替身持续 120 秒。敌人同时看见你和替身时，优先追踪较近的目标。"
		if skill(&"projection") >= 2: hint += Skills.rank_effect(&"projection",2)
		if skill(&"projection") >= 3: hint += Skills.rank_effect(&"projection",3)
		return hint
	var rank := skill(&"blade") if spell == BLADE else 0
	if rank == 3: return Skills.rank_effect(&"blade", rank) + "次数用完后可再次施放。"
	if rank: return KNIFE_HINT % (2 + rank)
	return HINTS[OPTIONS.find(spell)]

func missing_gun_slots() -> int:
	return maxi(0, Skills.Firearm.RESERVED_SLOTS - points.z - extra_spell_slots)

func spell_capacity(delta := 0) -> int:
	var total := points.z + extra_spell_slots + delta
	return Skills.Firearm.spell_limit(total) if skills.has(&"firearms") else total

func magazine_capacity(rank := -1) -> int:
	if rank < 0: rank = skill(&"firearms")
	if not rank: return 0
	var total := points.z + extra_spell_slots
	# Preview the same prefix kept by trim_spells, including multi-slot spells.
	var used := slot_cost(loadout,Skills.Firearm.spell_limit(total))
	return Skills.Firearm.capacity(rank,total - used)

func trim_spells() -> PackedStringArray:
	var removed := PackedStringArray()
	while used_slots() > spell_capacity():
		removed.append(loadout.pop_back().resource_name)
	return removed

func can_adjust_spell_slots(delta: int) -> bool:
	var next := extra_spell_slots + delta
	return next >= 0 and next <= Progress.EXTRA_SPELL_CAP and delta * Progress.SPELL_SLOT_PRICE <= remaining() and (delta > 0 or spell_capacity(delta) >= used_slots())

func adjust_spell_slots(delta: int) -> bool:
	if not can_adjust_spell_slots(delta): return false
	extra_spell_slots += delta
	trim_spells()
	return true

func restore_spells(paths: Array) -> void:
	loadout = spells_from_paths(paths)
	trim_spells()

static func trait_detail(index:int)->String:
	var text:=String(TranslationServer.translate(DETAILS[index]))
	return text % MANA_PER_TRAIT if index>=4 else text

static func spells_from_paths(paths: Array) -> Array[Resource]:
	var spells: Array[Resource] = []
	for path in paths:
		if not path is String: continue
		for spell in OPTIONS:
			if spell.resource_path == path and spell not in spells:
				spells.append(spell)
				break
	return spells

static func slot_cost(spells: Array, limit := -1) -> int:
	var count := 0
	for spell in spells:
		if limit >= 0 and count + spell.slot_cost > limit: break
		count += spell.slot_cost
	return count

func used_slots() -> int:
	return slot_cost(loadout)

func equip(spell: Resource, on: bool) -> void:
	if not on:
		loadout.erase(spell)
	elif spell in OPTIONS and spell not in loadout and used_slots() + spell.slot_cost <= spell_capacity():
		loadout.append(spell)

func _init(preset := Progress.active_preset, draft_for: Progress = null) -> void:
	if draft_for:
		progress = draft_for
		return
	progress = Progress.new(preset)
	var cfg := ConfigFile.new()
	var status := cfg.load(Progress.profile_path(storage_path,preset))
	if preset and status == ERR_FILE_NOT_FOUND:
		points = Vector3i(10,9,10)
		for site in SENSITIVE_SITES: adjust_sensitivity(site, mini(3,sensitivity_remaining()))
		for id in [&"home",&"swift",&"power"]: set_skill(id,true)
		for spell in [MUSCLE,INVISIBLE,CALM,REMOTE,BLADE,BLINK]: equip(spell,true)
		return
	if status == OK: _read_config(cfg)

func _read_config(cfg: ConfigFile) -> void:
	var p = cfg.get_value("build", "points", Vector3i.ZERO)
	var bonus = cfg.get_value("build", "exchanged", 0)
	if bonus is int and bonus >= 0 and bonus <= EXCHANGE_CAP:
		exchanged = bonus
	if p is Vector3i and p == p.clampi(0, Progress.ATTRIBUTE_CAP) and p.x+p.y+p.z <= budget():
		points = p
		for site: StringName in SENSITIVE_SITES:
			var value = cfg.get_value("sensitivity", site, 0)
			if value is int and value >= 0 and value <= SENSITIVITY_CAP:
				sensitivity[site] = value
		var extra = cfg.get_value("build","extra_slots",0)
		var saved_slots: int = extra if extra is int and extra >= 0 and extra <= remaining() else 0
		var bonus_slots = cfg.get_value("build","extra_spell_slots",0)
		if bonus_slots is int and bonus_slots >= 0 and bonus_slots <= Progress.EXTRA_SPELL_CAP and bonus_slots * Progress.SPELL_SLOT_PRICE <= remaining() - saved_slots:
			extra_spell_slots = bonus_slots
		restore_slots(saved_slots)
		var choices = cfg.get_value("build","rank_choices",{})
		if choices is Dictionary:
			for id in choices:
				if (id is StringName or id is String) and choices[id] is int:
					choose_rank(id,choices[id])
		var selected = cfg.get_value("build","skills",[])
		if selected is Array:
			for id in selected:
				if Skills.NAMES.has(id): set_skill(id,true)
		var ids = cfg.get_value("build", "spells", [MUSCLE.resource_path] if cfg.get_value("build", "muscle", false) else [])
		if ids is Array: restore_spells(ids)

static func stamina_capacity(force: int) -> int:
	return 100 + 5 * force

static func mana_capacity(magic: int) -> int:
	return 100 + 5 * magic

func budget() -> int:
	return mini(Progress.MAXIMUM, progress.budget + exchanged)

func can_exchange(delta: int) -> bool:
	if delta == 1:
		return exchanged < EXCHANGE_CAP and budget() < Progress.MAXIMUM
	return delta == -1 and exchanged > 0 and remaining() > 0

func exchange(delta: int) -> void:
	if can_exchange(delta):
		exchanged += delta

func spent() -> int:
	return points.x + points.y + points.z + extra_slots + extra_spell_slots * Progress.SPELL_SLOT_PRICE

func remaining() -> int:
	return budget() - spent()

func sensitivity_budget() -> int:
	# Spend earned points first. Exchanged points never generate another pair.
	var ordinary := mini(progress.budget, spent())
	return (ordinary >> 1) + exchanged

func restore_slots(saved_extra: int) -> void:
	# Detect the old sensitivity scale against the original budget, before refunding slots.
	extra_slots = saved_extra
	migrate_sensitivity()
	if saved_extra <= Skills.MAX_EXTRA: return
	extra_slots = Skills.MAX_EXTRA
	# Loaded runs must regenerate the same spring layout and loot pool.
	var order := skills.keys()
	for id in [&"affinity", &"luck"]:
		if skills.has(id):
			order.erase(id)
			order.push_front(id)
	var space := capacity()
	for id in order:
		if Skills.COST[id] <= space:
			space -= Skills.COST[id]
		else:
			set_skill(id, false)
	# Preserve the earlier allocations and only trim the excess from the last sites.
	var excess := -sensitivity_remaining()
	for i in range(SENSITIVE_SITES.size()-1, -1, -1):
		if excess <= 0: break
		var site: StringName = SENSITIVE_SITES.keys()[i]
		var trim := mini(excess, sensitivity.get(site, 0))
		if trim:
			sensitivity[site] -= trim
			excess -= trim

# Previous builds spent one sensitivity point per talent. Round across
# sites so splitting an odd count between two sites still gives a point.
func migrate_sensitivity() -> void:
	if sensitivity_remaining() >= 0: return
	var carry := 0
	for site: StringName in SENSITIVE_SITES:
		var value: int = sensitivity.get(site, 0) + carry
		sensitivity[site] = value >> 1
		carry = value % 2

func sensitivity_remaining() -> int:
	var available := sensitivity_budget()
	for site: StringName in SENSITIVE_SITES:
		available -= sensitivity.get(site, 0)
	return available

func adjust_sensitivity(site: StringName, delta: int) -> void:
	var value: int = sensitivity.get(site, 0) + delta
	if SENSITIVE_SITES.has(site) and value >= 0 and value <= SENSITIVITY_CAP and (delta < 0 or delta <= sensitivity_remaining()):
		sensitivity[site] = value

func can_save() -> bool:
	if points != saved_points(): return false
	return extra_spell_slots >= 0 and extra_spell_slots <= Progress.EXTRA_SPELL_CAP and used_slots() <= spell_capacity() \
		and sensitivity_remaining() == 0 and remaining() >= 0 and Skills.valid(skills,extra_slots)

func snapshot() -> Dictionary:
	var sites := {}
	for site in SENSITIVE_SITES: sites[site] = sensitivity.get(site,0)
	return {
		"points":points, "extra_slots":extra_slots, "extra_spell_slots":extra_spell_slots,
		"skills":skills.keys(), "rank_choices":rank_choices.duplicate(), "exchanged":exchanged,
		"spells":loadout.map(func(spell): return spell.resource_path), "sensitivity":sites
	}

static func _config(data: Dictionary) -> ConfigFile:
	var cfg := ConfigFile.new()
	for key in data:
		if key != "sensitivity": cfg.set_value("build",key,data[key])
	for site in data.sensitivity:
		cfg.set_value("sensitivity",site,data.sensitivity[site])
	return cfg

# Validate against current unlocks before replacing the editor's draft.
func preset_draft(data: Dictionary):
	if not data.get("sensitivity") is Dictionary: return null
	for key in data:
		if not key is String: return null
	for site in data.sensitivity:
		if not SENSITIVE_SITES.has(site): return null
	var draft = get_script().new(progress.preset,progress)
	draft._read_config(_config(data))
	if draft.snapshot() != data: return null
	return draft

func preset_path() -> String:
	return Progress.profile_path(storage_path,progress.preset).get_basename()+"_slots.cfg"

func save() -> bool:
	if not can_save(): return false
	var cfg := _config(snapshot())
	if cfg.save(Progress.profile_path(storage_path,progress.preset)) != OK:
		push_warning("Could not save talent settings.")
		return false
	return true
