extends RefCounted

const Progress := preload("res://player/escape_progress.gd")
const Skills := Progress.Skills
const Spell := preload("res://player/spell.gd")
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
	if id in [&"firearms", &"charged_burst"]: trim_spells()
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
# The only list of spells. Its order sets every spell list on screen.
# Keep these static var. On a const, GDScript freezes BLINK.reach and the like when it compiles,
# so a change made at run time would reach the text but not the effect.
static var PERCEPTION: Spell = preload("res://player/perception_spell.tres")
static var UNLOCK: Spell = preload("res://player/unlock_spell.tres")
static var BOLT: Spell = preload("res://player/magic_bolt_spell.tres")
static var MUSCLE: Spell = preload("res://player/muscle_spell.tres")
static var DECOY: Spell = preload("res://player/decoy_spell.tres")
static var INVISIBLE: Spell = preload("res://player/invisible_spell.tres")
static var CALM: Spell = preload("res://player/calm_spell.tres")
static var REMOTE: Spell = preload("res://player/remote_spell.tres")
static var BURST: Spell = preload("res://player/burst_spell.tres")
static var BLADE: Spell = preload("res://player/blade_spell.tres")
static var TELEPORT: Spell = preload("res://player/teleport_spell.tres")
static var DAZZLE: Spell = preload("res://player/dazzle_spell.tres")
static var BLINK: Spell = preload("res://player/blink_spell.tres")
static var BASICS := [PERCEPTION, UNLOCK, BOLT]
static var OPTIONS := [MUSCLE, DECOY, INVISIBLE, CALM, REMOTE, BURST, BLADE, TELEPORT, DAZZLE, BLINK]
static var SPELLS := BASICS + OPTIONS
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
var sensitivity: Dictionary[StringName, int] = {}
var loadout: Array[Resource] = []

func spell_cost(spell: Resource) -> int:
	if spell == BURST and skill(&"charged_burst") >= 2: return ceili(spell.mana_cost * 0.5)
	if spell == PERCEPTION and skill(&"ever_sight") == 3: return 0
	return spell.mana_cost * (Skills.DIRECT_BLADE_COST if spell == BLADE and skill(&"blade") >= 3 else 1)

func decoy_seconds() -> float:
	return DECOY.duration + (Skills.PROJECTION_SECONDS if skill(&"projection") else 0.0)

func spell_hint(spell: Resource) -> String:
	if spell_locked(spell):
		var rank := skill(&"charged_burst")
		if rank == 3:
			return "松开或蓄满 %d 秒瞄准，点击引爆。满蓄可保留，最高 %d 魔力、%d 倍伤害、%d 倍面积。" % [Skills.BURST_SECONDS[rank], spell_cost(spell) * Skills.BURST_POWER, Skills.BURST_POWER, Skills.BURST_MAX_AREA]
		return "按住蓄力，松开后点击引爆。%d 秒蓄满，最多 %d 魔力、%d 倍伤害。" % [Skills.BURST_SECONDS[rank], spell_cost(spell) * Skills.BURST_POWER, Skills.BURST_POWER]
	if spell == PERCEPTION and skill(&"ever_sight"):
		return Skills.description(&"ever_sight", skill(&"ever_sight"))
	if spell == DECOY and skill(&"projection"):
		var hint := "替身持续 %d 秒。敌人同时看见你和替身时，优先追踪较近的目标。" % decoy_seconds()
		if skill(&"projection") >= 2: hint += Skills.rank_effect(&"projection",2)
		if skill(&"projection") >= 3: hint += Skills.rank_effect(&"projection",3)
		return hint
	var rank := skill(&"blade") if spell == BLADE else 0
	if rank == 3: return Skills.rank_effect(&"blade", rank) + "次数用完后可再次施放。"
	return spell.text(spell.hint, {"uses": Skills.blade_uses(rank)} if rank else {})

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

func spell_locked(spell: Resource) -> bool:
	return spell == BURST and skills.has(&"charged_burst")

func trim_spells() -> PackedStringArray:
	var removed := PackedStringArray()
	# A draft can have zero slots before allocating magic. Keep the required
	# spell selected and let can_save() enforce its normal slot cost.
	if spell_locked(BURST) and BURST not in loadout: loadout.append(BURST)
	for i in range(loadout.size() - 1, -1, -1):
		if used_slots() <= spell_capacity(): break
		if spell_locked(loadout[i]): continue
		removed.append(loadout[i].resource_name)
		loadout.remove_at(i)
	return removed

func can_adjust_spell_slots(delta: int) -> bool:
	var next := extra_spell_slots + delta
	return next >= 0 and next <= Progress.EXTRA_SPELL_CAP and delta * Progress.SPELL_SLOT_PRICE <= remaining() and (delta > 0 or spell_capacity(delta) >= used_slots())

func adjust_spell_slots(delta: int) -> bool:
	if not can_adjust_spell_slots(delta): return false
	extra_spell_slots += delta
	trim_spells()
	return true

func restore_spells(ids: Array) -> void:
	loadout = spells_from_ids(ids)
	trim_spells()

static func trait_detail(index:int)->String:
	var text:=String(TranslationServer.translate(DETAILS[index]))
	return text % MANA_PER_TRAIT if index>=4 else text

static func _static_init() -> void:
	for table in [BASICS, OPTIONS, SPELLS]: table.make_read_only()

# Returns null for an unknown id.
static func find(saved: String) -> Resource:
	var id := Spell.id_of(saved)
	for spell in SPELLS:
		if spell.id == id: return spell
	return null

# A saved spell is a name: an id, or a 0.04 file path. Anything else names no spell.
static func _spell_of(saved: Variant) -> Resource:
	return find(saved) if saved is String else null

static func spells_from_ids(ids: Array) -> Array[Resource]:
	var spells: Array[Resource] = []
	for id in ids:
		var spell := _spell_of(id)
		if spell in OPTIONS and spell not in spells: spells.append(spell)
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
	if spell_locked(spell): return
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
		var ids = cfg.get_value("build", "spells", [MUSCLE.id] if cfg.get_value("build", "muscle", false) else [])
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
	if spell_locked(BURST) and BURST not in loadout: return false
	return extra_spell_slots >= 0 and extra_spell_slots <= Progress.EXTRA_SPELL_CAP and used_slots() <= spell_capacity() \
		and sensitivity_remaining() == 0 and remaining() >= 0 and Skills.valid(skills,extra_slots)

func snapshot() -> Dictionary:
	var sites := {}
	for site in SENSITIVE_SITES: sites[site] = sensitivity.get(site,0)
	return {
		"points":points, "extra_slots":extra_slots, "extra_spell_slots":extra_spell_slots,
		"skills":skills.keys(), "rank_choices":rank_choices.duplicate(), "exchanged":exchanged,
		"spells":loadout.map(func(spell): return spell.id), "sensitivity":sites
	}

# The 0.04 profile and presets compare the whole dictionary. Keep their
# original wire format even if an asset moves. Run saves use the bare id.
static func portable(data: Dictionary) -> Dictionary:
	if not data.get("spells") is Array: return data
	var result := data.duplicate()
	result.spells = data.spells.map(func(saved):
		var spell := _spell_of(saved)
		return "res://player/%s.tres" % spell.id if spell else saved)
	return result

static func _config(data: Dictionary) -> ConfigFile:
	var cfg := ConfigFile.new()
	for key in data:
		if key != "sensitivity": cfg.set_value("build",key,data[key])
	for site in data.sensitivity:
		cfg.set_value("sensitivity",site,data.sensitivity[site])
	return cfg

# Version 0.04 preset slots name spells by file path, while snapshot() uses ids.
# An unknown name is left as it is, so its slot is still rejected.
static func preset_data(data: Dictionary) -> Dictionary:
	if not data.get("spells") is Array: return data
	var result := data.duplicate()
	result.spells = data.spells.map(func(saved):
		var spell := _spell_of(saved)
		return spell.id if spell else saved)
	return result

# Validate against current unlocks before replacing the editor's draft.
func preset_draft(data: Dictionary):
	data = preset_data(data)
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
	var cfg := _config(portable(snapshot()))
	if cfg.save(Progress.profile_path(storage_path,progress.preset)) != OK:
		push_warning("Could not save talent settings.")
		return false
	return true
