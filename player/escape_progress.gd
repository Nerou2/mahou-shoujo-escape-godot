extends RefCounted

const Bonus := preload("res://player/escape_bonus.gd")
const Session := preload("res://player/save_session.gd")
const Ledger := preload("res://player/coin_ledger.gd")
const Skills := preload("res://player/skills.gd")
const Remote := preload("res://items/remote.gd")
const Inventory := preload("res://player/inventory.gd")
const Pool := preload("res://player/star_pool.gd")
const DrawCache := preload("res://player/draw_cache.gd")
const Collection := preload("res://player/gear_collection.gd")
const Terms := preload("res://factory/terms.gd")
const MEDALS := [20,30,40,50,60,75,95,120,150]
# The original thresholds also identify the plates and shader motifs.
const MEDAL_IDS := [20,30,40,50,60,70,80,90,100]
const INITIAL := 12
const ATTRIBUTE_CAP := 10
const EXTRA_SPELL_CAP := 3
const SPELL_SLOT_PRICE := 2
const MAXIMUM := 3 * ATTRIBUTE_CAP + Skills.MAX_EXTRA + EXTRA_SPELL_CAP * SPELL_SLOT_PRICE
const ESCAPE_XP := 1
const IRON_COINS := 10
const INCOME_PARTS := 3
const PARTS_PER_COIN := 4
const IRON_INCOME := IRON_COINS * float(INCOME_PARTS) / PARTS_PER_COIN
# Store hundredths, so even a single low-tier file keeps its full alert bonus.
const PER_LEVEL := 1000
# The preset profile starts at this many levels before it is first saved.
const STARTER_LEVELS := 17
# Count only permanent purchases. Exchanged points can be refunded.
const MAX_LEVEL := 1 + MAXIMUM - INITIAL
const LIMIT := (MAX_LEVEL - 1) * PER_LEVEL
# Keep the save generation independent of patch versions and UI settings.
const SAVE_PREFIX := "g3_"
const SLOT_FOLDER := SAVE_PREFIX + "slot%d"
const SAVE_GAME := "0.05"
static func _save_file(file: String) -> bool:
	return file.ends_with(".cfg") or file.ends_with(".sav") or file.ends_with(".sav.bak")

static func select_prefix(files: PackedStringArray, folder := "user://", fallback := SAVE_PREFIX) -> String:
	for file in files:
		if file.begins_with(SAVE_PREFIX) and _save_file(file): return folder.path_join(SAVE_PREFIX)
	return "" if fallback.is_empty() else folder.path_join(fallback)

static func _writable(folder: String) -> bool:
	var path := folder.path_join(".save_probe_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	var probe := FileAccess.open(path,FileAccess.WRITE)
	if not probe: return false
	probe.store_8(1)
	probe.close()
	return DirAccess.remove_absolute(path) == OK

# Copy only into a fresh save set. Never remove the original or merge two profiles.
static func _copy_profile(files: PackedStringArray, source: String, folder: String) -> bool:
	var copied: Array[String] = []
	for file in files:
		if not _save_file(file) or not file.begins_with(source.get_file()): continue
		var src := source.get_base_dir().path_join(file)
		var dst := folder.path_join(file)
		if not FileAccess.file_exists(dst):
			copied.append(dst)
			if DirAccess.copy_absolute(src,dst) == OK and FileAccess.get_sha256(src) == FileAccess.get_sha256(dst):
				continue
		for path in copied: DirAccess.remove_absolute(path)
		return false
	return not copied.is_empty()

static func windows_prefix(home: String, folder: String, writable := _writable) -> String:
	var files := DirAccess.get_files_at(home)
	var existing := select_prefix(files,home,"")
	var has_folder := DirAccess.dir_exists_absolute(folder)
	var portable := select_prefix(DirAccess.get_files_at(folder),folder,"") if has_folder else ""
	if not portable.is_empty() and writable.call(folder): return portable
	var local := home.path_join(SAVE_PREFIX) if existing.is_empty() else existing
	if not existing.is_empty() and writable.call(home): return existing
	if not portable.is_empty(): return portable
	if not has_folder:
		if existing.is_empty() and writable.call(home): return local
		if DirAccess.make_dir_absolute(folder) != OK: return local
	if not writable.call(folder): return local
	if existing.is_empty(): return folder.path_join(SAVE_PREFIX)
	return folder.path_join(existing.get_file()) if _copy_profile(files,existing,folder) else existing

static func _profile_prefix() -> String:
	if OS.has_feature("windows") and OS.has_feature("public_release"):
		return windows_prefix("user://",OS.get_executable_path().get_base_dir().path_join("Saves"))
	return select_prefix(DirAccess.get_files_at("user://"))

static var profile_prefix := _profile_prefix()
static var storage_path := profile_prefix + "escape_progress.cfg"
const MAX_SLOT := 4
static var active_slot: int = 0

static func saves_root() -> String:
	return profile_prefix.get_base_dir()

static func active_name() -> String:
	if Session.current:
		if Session.current.number == Session.AUTO: return TranslationServer.translate("自动存档")
		return TranslationServer.translate("存档 %02d") % Session.current.number
	return TranslationServer.translate(slot_name(active_slot))

static func slot_name(id: int) -> String:
	if id == 0: return "个人档"
	if id == 1: return "预设档"
	return "槽位 %d" % id

# A bool from old callers maps to 0/1. A transaction always keeps its own slot.
static func profile_path(path: String, selected = active_slot) -> String:
	var id: int = int(selected)
	if id == 0: return path
	if id == 1: return path.get_basename() + "_preset.cfg"
	if id < 2 or id > MAX_SLOT: return ""
	var folder: String = saves_root().path_join(SLOT_FOLDER % id)
	return folder.path_join(path.get_file())

static func run_slot(data: Dictionary) -> int:
	var id = data.get("slot", 1 if data.get("preset",false) else 0)
	if not id is int or id < 0 or id > MAX_SLOT: return -1
	if data.has("preset") and data.preset != (id == 1): return -1
	return id

static func owns_run(data: Dictionary) -> bool:
	var id := run_slot(data)
	if id < 0: return false
	var cfg := ConfigFile.new()
	var result := cfg.load(profile_path(storage_path,id))
	if result == ERR_FILE_NOT_FOUND: return id < 2 and not data.has("profile_id")
	if result != OK: return false
	var generation = cfg.get_value("escape","profile_id","")
	return generation is String and generation == data.get("profile_id","")

static func slot_exists(id: int) -> bool:
	if id == 0 or id == 1: return true
	if id < 2 or id > MAX_SLOT: return false
	var folder: String = saves_root().path_join(SLOT_FOLDER % id)
	return FileAccess.file_exists(folder.path_join(storage_path.get_file()))

static func list_slots() -> Array[int]:
	var ids: Array[int] = [0, 1]
	for id in range(2, MAX_SLOT + 1):
		if slot_exists(id): ids.append(id)
	return ids

static func next_free_slot() -> int:
	var root_dir: DirAccess = DirAccess.open(saves_root())
	if not root_dir: return -1
	for id in range(2, MAX_SLOT + 1):
		var name: String = SLOT_FOLDER % id
		if root_dir.file_exists(name): continue
		if not root_dir.dir_exists(name): return id
		if OS.has_feature("windows") and root_dir.is_link(name): continue
		var folder: DirAccess = DirAccess.open(saves_root().path_join(name))
		if folder:
			folder.include_hidden = true
			if folder.get_files().is_empty() and folder.get_directories().is_empty(): return id
	return -1

var slot: int
# An imported profile owns a fresh generation. Restores keep the original generation.
var profile_id := ""
var preset: bool:
	get: return slot == 1
var credit := 0
var run_id := ""
var _awards := {}
var _settlements := {}
var _best_danger := Vector2(-1,-1)
var _cleared_terms := {}
var _former_clears := {}

func _record_clear(row: Dictionary) -> void:
	var mode := int(row.get("hard",false)==true)
	_best_danger[mode] = maxf(_best_danger[mode],Terms.settlement_danger(row))
	var terms = row.get("terms")
	var former: bool = row.get("term_revision",0)==0
	if Terms.valid(terms,former):
		for key in terms:
			if former: _former_clears[key] = maxi(_former_clears.get(key,0),terms[key])
			var level := Terms.cleared_level(key,terms[key],former)
			if level: _cleared_terms[key] = maxi(_cleared_terms.get(key,0),level)

func _index_clears() -> void:
	if _best_danger.x>=0: return
	_best_danger = Vector2.ZERO
	for id in _settlements:
		if _awards.has(id) and _settlements[id] is Dictionary:
			_record_clear(_settlements[id])

func best_danger(hard := false) -> float:
	_index_clears()
	return _best_danger[int(hard)]

func cleared_term_level(key: String, former := false) -> int:
	_index_clears()
	return (_former_clears if former else _cleared_terms).get(key,0)

func medal_limit(hard := false) -> int:
	return medal_tier(best_danger(true) if hard else maxf(best_danger(),best_danger(true)))

func medal_number(tier: int, hard := false) -> float:
	return maxf(tier,best_danger(hard)) if tier==MEDALS.back() else tier

static func medal_tier(score: float) -> int:
	for i in range(MEDALS.size()-1,-1,-1):
		if score>=MEDALS[i]: return MEDALS[i]
	return 0

func medal_mode() -> bool:
	return archive.get("medal_mode",false)==true

func worn_medal(hard := false) -> int:
	var tier = archive.get("hard_medal" if hard else "medal",0)
	return tier if tier is int and tier in MEDALS and tier<=medal_limit(hard) else 0

func wear_medal(tier: int, hard := false) -> bool:
	if tier!=0 and (tier not in MEDALS or tier>medal_limit(hard)): return false
	var next := archive.duplicate()
	next.medal = worn_medal(false) if hard else tier
	next.hard_medal = tier if hard else worn_medal(true)
	next.medal_mode = hard
	return _commit(next,tapes)

func settled_runs() -> Array:
	var ids := _awards.keys()
	# ConfigFile serializes dictionary keys in lexical order.
	ids.sort_custom(func(a,b): return _sequence(a) > _sequence(b))
	return ids

func _sequence(id: String) -> int:
	var row = _settlements.get(id)
	return row.order if row is Dictionary and row.get("order") is int else 0

func settlement(id: String) -> Dictionary:
	var data = _settlements.get(id)
	var row: Dictionary = data.duplicate(true) if data is Dictionary else {}
	row["xp"] = _awards.get(id,0)
	row["tapes"] = _tape_awards.get(id,{}).duplicate()
	return row
var tapes := {}
var _tape_awards := {}
var archive := Pool.initial()
var readable := true
var _ledger: Ledger

func check_balance() -> void:
	if not readable: return
	var amount = archive.get("coins")
	if amount is int and amount == _ledger.saved_balance(): return
	_ledger.mark()
	# Commit the edit against this window's last saved revision before charging a draw.
	if amount is int and amount >= 0:
		var next := archive.duplicate()
		if _persist(next,tapes,credit,_awards,_tape_awards,_settlements):
			archive.revision = next.revision
			_ledger.remember(amount)
			return
	archive.coins = _ledger.saved_balance()

func opening_locked() -> bool:
	check_balance()
	return _ledger.locked()

func checked_coins(amount: Variant, expected: int) -> int:
	if not amount is int or amount != expected: _ledger.mark()
	return expected

func check_bonus(bonus: Bonus) -> int:
	if not bonus: return 0
	bonus.coins = checked_coins(bonus.coins,bonus.expected_coins())
	return bonus.coins

func check_reward(row: Dictionary, reward: Dictionary) -> void:
	for key in reward:
		if not row.get(key) is int or row[key] != reward[key]:
			row[key] = checked_coins(row.get(key),reward[key])

func skill_level(id: StringName) -> int:
	return Skills.level(tapes.get(id,0),id)

func gains(carried: Dictionary) -> Dictionary:
	var prior: Dictionary = _tape_awards.get(run_id,{})
	var result := {}
	for id in carried:
		var count: int = carried[id] - prior.get(id,0)
		if count > 0: result[id] = count
	return result

# All slots from one run share the highest payout already credited.
func unclaimed(amount: int) -> int:
	return maxi(0, amount - _awards.get(run_id, 0))

var level: int:
	get: return level_at(credit)
var budget: int:
	get: return capacity(credit)

class Cargo:
	var bonus: Bonus
	var custody_count := 0
	var gate_patterns := []
	var recordings := {}
	var supplies := {}
	var supply_samples := {}
	var relics := []
	var tiers := [0, 0, 0]
	var count := 0
	var score := 0
	var held_card := false
	var stored_card := false
	var thigh_card := false
	var lost_pockets := 0

	func _init(inventory: Inventory, exit_code: StringName, pocket_limit := Inventory.MAX_POCKETS) -> void:
		var hands := Inventory.Slot.size()
		for i in Inventory.THIGH_START + inventory.thighs.size():
			var item := inventory.drag_item(i)
			if not item: continue
			if i >= hands and i < Inventory.THIGH_START:
				if pocket_limit <= 0:
					lost_pockets += 1
					continue
				pocket_limit -= 1
			if item.has_key(exit_code):
				if i < hands: held_card = true
				elif Inventory.is_thigh(i): thigh_card = true
				else: stored_card = true
			if item.rarity == Inventory.Item.Rarity.RARE and (item.relic != Inventory.Item.Relic.NONE or item is Remote or Pool.Catalog.once(item.supply_id)):
				relics.append(item)
			elif item.supply_id and Pool.supply(item.supply_id) and item.remaining_uses > 0:
				var key := Pool.stock_key(item.supply_id,item.uses_spent,item.last_pick_use)
				supply_samples[key] = item
				supplies[key] = supplies.get(key,0) + item.quantity
			if item.recording_id:
				for tape in item.stack_items():
					if Skills.NAMES.has(tape.recording_id):
						recordings[tape.recording_id] = recordings.get(tape.recording_id,0) + 1
			for file in item.documents():
				tiers[file.tier - 1] += 1
				count += 1
				score += file.tier

	func earned(alert: int) -> int:
		return (ESCAPE_XP + score) * (100 + clampi(alert, 0, 100))

static func level_at(amount: int) -> int:
	return 1 + floori(float(clampi(amount, 0, LIMIT)) / PER_LEVEL)

static func capacity(amount: int) -> int:
	return INITIAL + level_at(amount) - 1

static func xp_label(amount: int) -> String:
	if level_at(amount) == MAX_LEVEL: return "已满级"
	return "%s / %s" % [format_credit(amount % PER_LEVEL), format_credit(PER_LEVEL)]

static func income_formula(row: Dictionary) -> String:
	var base: int = row.base_coins
	var formula := str(base) if base == row.gross_coins else "%d → %d" % [row.gross_coins,base]
	formula += " × %d%%" % (100.0 * INCOME_PARTS / PARTS_PER_COIN)
	if row.get("coin_carry",0) > 0:
		formula += " + " + str(float(row.coin_carry) / PARTS_PER_COIN)
	return formula

static func format_credit(amount: int) -> String:
	return String.num(amount / 100.0, 2).trim_suffix(".0")

func _init(selected = active_slot) -> void:
	slot = int(selected)
	_ledger = Ledger.new(profile_path(storage_path,slot),Session.for_origin(slot))
	var amount := _read()
	readable = amount >= 0
	if readable: credit = amount
	_ledger.remember(archive.coins)

func _starter() -> void:
	for id in Skills.COMMON: tapes[id] = Skills.thresholds(id)[1]
	for id in Skills.UNCOMMON: tapes[id] = Skills.thresholds(id)[0]
	archive.vouchers = 3
	archive.coins = 80
	credit = STARTER_LEVELS * PER_LEVEL

# ---- Cross-revision compatibility -------------------------------------------
# Items and skills added by other revisions stay in their original archive
# fields so returning to that revision still finds them. This revision only
# treats them as unreadable for its own pool; it never offers them for use.
static func is_known_supply_id(id) -> bool:
	if not (id is StringName or id is String): return false
	return Pool.supply(StringName(String(id)))

static func is_known_stock_key(key) -> bool:
	return key is String and is_known_supply_id(key.get_slice("/", 0))

static func _is_known_prize(id) -> bool:
	if not (id is StringName or id is String): return false
	var sid := StringName(String(id))
	return Pool.supply(sid) or Skills.NAMES.has(sid) or Pool.CHOICE_GROUPS.has(sid) or Pool.Skins.LIST.has(sid)

func cabinet() -> Array:
	return archive.get("cabinet",[])

func collect_gear(entry: Dictionary) -> bool:
	if entry in cabinet(): return true
	var next := archive.duplicate(true)
	next.cabinet = cabinet()+[entry]
	return _commit(next,tapes)

# Unknown stock keys and history prizes pass a structural check and stay in
# place; the official Pool.valid() still validates every entry this revision
# knows. Unknown entries are never offered for packing or withdrawal.
static func valid_archive(data: Variant) -> bool:
	if not data is Dictionary or not Collection.valid(data.get("cabinet",[])): return false
	var carry = data.get("coin_quarters",0)
	if not carry is int or carry < 0 or carry >= PARTS_PER_COIN: return false
	var stock = data.get("stock")
	var history = data.get("history")
	if not stock is Dictionary or not history is Array: return false
	var known_stock := {}
	for key in stock:
		if not key is String or not stock[key] is int or stock[key] <= 0: return false
		if is_known_stock_key(key): known_stock[key] = stock[key]
	var known_history := []
	for prize in history:
		if not prize is Dictionary: return false
		var id = prize.get("id")
		if not (id is StringName or id is String) or String(id).is_empty(): return false
		if _is_known_prize(id):
			var known_prize: Dictionary = prize.duplicate(false)
			known_prize["id"] = StringName(String(id))
			known_history.append(known_prize)
		elif prize.get("stars") not in [3, 4, 5]:
			return false
	var known: Dictionary = data.duplicate(true)
	known["stock"] = known_stock
	known["history"] = known_history
	return Pool.valid(known)

# Read-only preflight shared by _read() and the save-transfer panel: returns
# "" when this revision can load the progress config, otherwise the reason.
static func config_problem(cfg: ConfigFile, repair_wallet := false) -> String:
	var generation = cfg.get_value("escape","profile_id","")
	if not generation is String or (not generation.is_empty() and (generation.length() != 32 or not generation.is_valid_hex_number())):
		return "档案编号无效"
	if not cfg.get_value("escape","settlements",{}) is Dictionary: return "结算记录无效"
	var awards = cfg.get_value("escape", "awards", {})
	if not awards is Dictionary: return "awards 字段不是字典"
	var totals = cfg.get_value("escape", "tapes", {})
	var history = cfg.get_value("escape", "tape_awards", {})
	if not totals is Dictionary or not history is Dictionary: return "tapes 或 tape_awards 字段不是字典"
	for id in totals:
		if not totals[id] is int or totals[id] < 0: return "录像带数量无效"
	for row in history.values():
		if not row is Dictionary: return "录像带奖励记录无效"
		for amount in row.values():
			if not amount is int or amount < 0: return "录像带奖励数量无效"
	var stored = cfg.get_value("escape", "archive", Pool.initial())
	if stored is Dictionary:
		if not stored.has("common_vouchers"): stored.common_vouchers = 0
		if not stored.has("santa_hat"): stored.santa_hat = Pool.Hat.UNCLAIMED
	if not valid_archive(stored):
		if not (repair_wallet and stored is Dictionary and cfg.has_section("wallet") and valid_archive(stored.merged({"coins":0},true))):
			return "archive 字段结构或已知物品数据无效"
	var amount = cfg.get_value("escape", "credit", -1)
	if not amount is int or amount < 0 or amount > LIMIT: return "credit 无效或超出范围"
	return ""

# Data this revision can load but cannot use, grouped for the transfer panel
# and the warehouse's unknown-items pack. Values are counts.
static func compat_report(cfg: ConfigFile) -> Dictionary:
	var report := {"stock": {}, "history": {}, "tapes": {}}
	var archive = cfg.get_value("escape", "archive", null)
	if archive is Dictionary:
		var stock = archive.get("stock", {})
		if stock is Dictionary:
			for key in stock:
				if key is String and stock[key] is int and not is_known_stock_key(key):
					report.stock[key] = stock[key]
		var history = archive.get("history", [])
		if history is Array:
			for prize in history:
				if not prize is Dictionary: continue
				var id = prize.get("id")
				if (id is StringName or id is String) and not _is_known_prize(id):
					var name := String(id)
					report.history[name] = report.history.get(name, 0) + 1
	var tapes = cfg.get_value("escape", "tapes", {})
	if tapes is Dictionary:
		for id in tapes:
			if (id is StringName or id is String) and tapes[id] is int and not Skills.NAMES.has(StringName(String(id))):
				report.tapes[String(id)] = tapes[id]
	return report

func _read() -> int:
	var config := ConfigFile.new()
	var error := _ledger.load_config(config)
	if error == ERR_FILE_NOT_FOUND or (error == OK and not config.has_section("escape") and config.get_value("wallet","fixed",false)==true):
		# Revision players could save a build or run before their first settlement.
		if preset: _starter()
		if error == OK: _ledger.mark()
		return credit
	if error != OK: return -1
	if not config_problem(config,true).is_empty(): return -1
	profile_id = config.get_value("escape","profile_id","")
	_ledger.profile_id = profile_id
	var awards = config.get_value("escape", "awards", {})
	var totals = config.get_value("escape","tapes",{})
	var history = config.get_value("escape","tape_awards",{})
	var stored = config.get_value("escape","archive",Pool.initial())
	var saved = config.get_value("escape","settlements",{})
	if saved is Dictionary: _settlements = saved
	if stored is Dictionary:
		if not stored.has("common_vouchers"): stored.common_vouchers = 0
		if not stored.has("santa_hat"): stored.santa_hat = Pool.Hat.UNCLAIMED
		_ledger.read(config,stored,_settlements)
	if not stored is Dictionary or not stored.get("coins") is int or stored.coins < 0: return -1
	archive = stored
	tapes = totals
	_tape_awards = history
	_awards = awards
	# Resolve the legacy shared slot before a new settlement can change its provenance.
	if archive.has("medal") and not archive.has("medal_mode"):
		var tier = archive.medal
		var hard: bool = tier is int and tier in MEDAL_IDS and tier<=best_danger(true) and (tier>best_danger() or (tier==MEDAL_IDS.back() and best_danger(true)>best_danger()))
		archive.medal_mode = hard
		if hard:
			archive.hard_medal = tier
			archive.medal = 0
	# Keep a legacy plate only if the original record qualifies for its new threshold.
	for key in ["medal","hard_medal"]:
		var old = archive.get(key,0)
		if old is int and old in MEDAL_IDS and old not in MEDALS:
			var limit := medal_limit(key=="hard_medal")
			archive[key] = mini(MEDALS[MEDAL_IDS.find(old)],limit)
	return config.get_value("escape","credit")

# Use the escape bonus first, then whole files from lowest to highest grade.
func conversion(cargo: Cargo, alert: int) -> Array:
	if not new_cargo(): return [0,0,0]
	var rate := 100 + clampi(alert,0,100)
	var need := maxi(0,LIMIT - credit - ESCAPE_XP * rate)
	var spare := cargo.tiers.duplicate()
	for i in 3:
		var unit := (i+1) * rate
		var used := mini(spare[i],ceili(float(need)/unit))
		spare[i] -= used
		need = maxi(0,need-used*unit)
	return spare

static func custody_percent(count: int) -> int:
	return 100 + mini(count,5) * 10

static func escape_coins(gross: int) -> int:
	var middle := clampi(gross-70,0,60)
	var tail := maxi(0,gross-130)
	return mini(gross,70) + floori(middle*0.5 + tail*0.2)

# Apply the income rate after the original payout curve. Quotes never consume the carry.
func coin_income(base: int) -> Vector2i:
	var parts: int = base * INCOME_PARTS + archive.get("coin_quarters",0)
	return Vector2i(floori(float(parts) / PARTS_PER_COIN),parts % PARTS_PER_COIN)

func coin_reward(cargo: Cargo, alert: int) -> Dictionary:
	var spare := conversion(cargo,alert)
	var bonus := floori(clampi(alert,0,100)/10.0) if new_cargo() else 0
	var total := bonus + (cargo.relics.size() * Pool.RATES[2] if new_cargo() else 0)
	for i in 3: total += spare[i] * Pool.RATES[i]
	var extra := check_bonus(cargo.bonus) if new_cargo() else 0
	total += extra
	# Apply once to the shipment. Rounding each source separately loses coins.
	var rate := custody_percent(cargo.custody_count)
	var payout := floori(total * rate / 100.0)
	var base := escape_coins(payout)
	return {"spare":spare,"alert":bonus,"total":coin_income(base).x,"bound":extra,
		"base_coins":base,"coin_carry":archive.get("coin_quarters",0),
		"custody_bonus":payout-total,"gross_coins":payout}

static func coin_fields(cargo: Cargo, reward: Dictionary) -> Dictionary:
	return {"coins":reward.total,"alert_bonus":reward.alert,"bound":reward.bound,
		"custody_bonus":reward.custody_bonus,"gross_coins":reward.gross_coins,
		"base_coins":reward.base_coins,"coin_carry":reward.coin_carry,
		"relic_coins":cargo.relics.size()*Pool.RATES[2]}

# One physical shipment per run across all its save slots.
func new_cargo() -> bool:
	return not _awards.has(run_id)

func bank(target: int, carried := {}, cargo: Cargo = null, alert := 0, summary := {}) -> bool:
	check_balance()
	if target < credit or target > LIMIT: return false
	var added := gains(carried)
	var first := cargo != null and new_cargo()
	var owned := cabinet()
	var unlocks := cargo.gate_patterns.filter(func(entry): return entry not in owned) if cargo else []
	if target == credit and added.is_empty() and not first and unlocks.is_empty(): return true
	var next := archive.duplicate(true)
	if not unlocks.is_empty(): next.cabinet = owned + unlocks
	var awards := _awards.duplicate()
	if not run_id.is_empty():
		awards[run_id] = awards.get(run_id,0) + target - credit
	var payment := 0
	if first:
		var reward := coin_reward(cargo,alert)
		payment = reward.base_coins
		if not summary.is_empty(): check_reward(summary,coin_fields(cargo,reward))
		for key in cargo.supplies:
			next.stock[key] = next.stock.get(key,0) + cargo.supplies[key]
	var totals := tapes.duplicate()
	var history := _tape_awards.duplicate()
	var row: Dictionary = history.get(run_id,{}).duplicate()
	for id in added:
		if not Skills.NAMES.has(id): return false
		Pool.add_tape(next,totals,id,added[id])
		row[id] = carried[id]
	if not row.is_empty(): history[run_id] = row
	var records := _settlements.duplicate()
	if not run_id.is_empty() and not summary.is_empty():
		if first:
			var snapshot := summary.duplicate(true)
			snapshot["danger"] = Terms.settlement_danger(summary,true)
			snapshot["order"] = awards.size()
			records[run_id] = snapshot
		elif records.has(run_id) and records[run_id] is Dictionary:
			# Replays credit only the difference. Preserve the original shipment and level.
			var record: Dictionary = records[run_id].duplicate()
			var extras: Array = record.get("extras",[]).duplicate()
			extras.append([summary.date,target-credit,added])
			record["extras"] = extras
			records[run_id] = record
	if not _commit(next,totals,target,awards,history,records,payment): return false
	if first and not summary.is_empty() and not run_id.is_empty() and _best_danger.x>=0:
		_record_clear(records[run_id])
	return true

# Award the boss separately from the evacuation shipment. All saves share run_id.
func defeat_iron() -> int:
	if run_id.is_empty(): return -1
	var history := _tape_awards.duplicate(true)
	var row: Dictionary = history.get(run_id,{})
	if row.has(&"miracle"): return 0
	var next := archive.duplicate(true)
	var totals := tapes.duplicate()
	var extra := Pool.add_tape(next,totals,&"miracle",1)
	row[&"miracle"] = 1
	history[run_id] = row
	if not _commit(next,totals,credit,_awards,history,_settlements,IRON_COINS): return -1
	return 4 if extra else skill_level(&"miracle")

func select_skin_up(id: StringName) -> bool:
	if id != &"" and id not in Pool.Skins.remaining(archive): return false
	var next := archive.duplicate(true)
	next.skin_pool = Pool.Skins.counters(next)
	if next.skin_pool.get("up",&"") == id: return true
	# The guarantee belongs to the pool and survives changing or clearing the target.
	if id == &"": next.skin_pool.erase("up")
	else: next.skin_pool.up = id
	return _commit(next,tapes,credit,_awards,_tape_awards,_settlements,0,true)

func draw_prizes(count: int, skin_pool := false) -> Array:
	check_balance()
	if count not in [1,10] or archive.coins < count: return []
	var next := archive.duplicate(true)
	var totals := tapes.duplicate()
	var results := []
	var cache := DrawCache.new(profile_prefix,next.get("draw_id",""))
	if skin_pool: next.skin_pool = Pool.Skins.counters(next)
	for i in count:
		var candidates := Pool.Skins.remaining(next) if skin_pool else []
		if skin_pool and candidates.is_empty(): break
		var prize := cache.pull(next.skin_pool if skin_pool else next,candidates)
		if skin_pool: prize.skin_pool = true
		Pool.grant(next,totals,prize)
		results.append(prize.duplicate())
	if results.is_empty() or not _commit(next,totals,credit,_awards,_tape_awards,_settlements,-results.size(),true): return []
	cache.flush()
	return results

var wears_santa_hat: bool:
	get: return archive.santa_hat == Pool.Hat.ON

func toggle_santa_hat() -> bool:
	if archive.santa_hat == Pool.Hat.UNCLAIMED: return false
	var next := archive.duplicate(true)
	next.santa_hat = Pool.Hat.OFF if archive.santa_hat == Pool.Hat.ON else Pool.Hat.ON
	return _commit(next,tapes)

func choose(id: StringName, voucher: bool) -> bool:
	if id == &"miracle": return false
	if not Skills.NAMES.has(id) or skill_level(id) == 3: return false
	var group := Skills.group(id)
	var next := archive.duplicate(true)
	if voucher:
		if not Pool.VOUCHER_KEYS.has(group): return false
		var key: String = Pool.VOUCHER_KEYS[group]
		if next[key] < 1: return false
		next[key] -= 1
	else:
		if next.shards[group] < 2: return false
		next.shards[group] -= 2
	var totals := tapes.duplicate()
	Pool.add_tape(next,totals,id,1)
	return _commit(next,totals)

func withdraw(keys: Array, magic: int) -> bool:
	if keys.is_empty() or keys.size() > Inventory.pocket_capacity(magic): return false
	var next := archive.duplicate(true)
	for key in keys:
		if not is_known_stock_key(key): return false
		if keys.count(key) > Pool.pack_limit(archive.stock,key): return false
		next.stock[key] -= 1
		if next.stock[key] == 0: next.stock.erase(key)
	return _commit(next,tapes)

# Commit pity, rewards, and costs in a single replacement. An older window
# or a failed write must not rewind another successful transaction.
func _commit(next: Dictionary, totals: Dictionary, target := credit, awards := _awards, history := _tape_awards, records := _settlements, payment := 0, immediate := false) -> bool:
	check_balance()
	if not next.get("coins") is int or next.coins != archive.coins: _ledger.mark()
	# Persist the fractional reward and whole coins together. Spending stays at face value.
	if payment > 0:
		var income := coin_income(payment)
		next["coin_quarters"] = income.y
		payment = income.x
	next.coins = archive.coins + payment
	if next.coins < 0: return false
	if not _persist(next,totals,target,awards,history,records,immediate): return false
	archive = next
	_ledger.remember(archive.coins)
	_settlements = records
	_awards = awards
	tapes = totals
	_tape_awards = history
	credit = target
	return true

func _persist(next: Dictionary, totals: Dictionary, target: int, awards: Dictionary, history: Dictionary, records: Dictionary, immediate := false) -> bool:
	if _ledger.session != Session.for_origin(slot): return false
	var disk = get_script().new(slot)
	if not readable or not disk.readable or disk.profile_id != profile_id or disk.credit != credit or disk.archive.revision != archive.revision or disk.archive.coins != _ledger.saved_balance(): return false
	next.revision = archive.revision + 1
	return _ledger.save(_config(next,totals,target,awards,history,records),immediate)

func _config(next := archive, totals := tapes, target := credit, awards := _awards, history := _tape_awards, records := _settlements) -> ConfigFile:
	var config := ConfigFile.new()
	if not profile_id.is_empty(): config.set_value("escape","profile_id",profile_id)
	config.set_value("escape","credit",target)
	config.set_value("escape","awards",awards)
	config.set_value("escape","tapes",totals)
	config.set_value("escape","tape_awards",history)
	config.set_value("escape","archive",next)
	config.set_value("escape","settlements",records)
	_ledger.stamp(config,next.coins,records)
	return config
