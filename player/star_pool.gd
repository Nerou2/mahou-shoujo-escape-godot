extends RefCounted

const Skills := preload("res://player/skills.gd")
const Catalog := preload("res://items/catalog.gd")
const Draw := preload("res://items/draw.gd")
# Lists come from items.json, in file or list order.
static var COMMON := Catalog.pool(1)
static var UNCOMMON := Catalog.pool(2)
const CARDS := Catalog.CARDS
const CHOICE := &"choice"
const COMMON_CHOICE := &"common_choice"
const CHOICE_GROUPS := {CHOICE:2, COMMON_CHOICE:0}
const VOUCHER_KEYS := {2:"vouchers", 0:"common_vouchers"}
const RATES := [1,3,10]
const HISTORY := 100
const Skins := preload("res://player/skins.gd")
enum Hat { UNCLAIMED, OFF, ON }
const PENDING := &"archive_loadout"

static func initial() -> Dictionary:
	return {"version":1, "revision":0, "coins":0, "stock":{}, "shards":[0,0,0], "vouchers":0, "common_vouchers":0,
		"four":0, "five":0, "tape_due":false, "choice_due":false, "radiance":1,
		"draws":0, "history":[], "santa_hat":Hat.UNCLAIMED}

static func supply(id: StringName) -> bool:
	return Catalog.stocks(id)

static func stock_key(id: StringName, spent := 0, last_pick := false) -> String:
	return "%s/%d" % [id,spent] + ("/last" if last_pick else "")

static func is_card_key(key: String) -> bool:
	return key.get_slice("/",0) in CARDS

static func pack_limit(stock: Dictionary, key: String) -> int:
	var count: int = stock.get(key,0)
	return mini(count,1) if is_card_key(key) else count

static func valid(data: Variant) -> bool:
	if not data is Dictionary: return false
	if data.has("draw_id") and (not data.draw_id is String or data.draw_id.length()!=32 or not data.draw_id.is_valid_hex_number()): return false
	var schema := initial()
	for key in schema:
		var field = data.get(key)
		if typeof(field) != typeof(schema[key]) or (field is int and field < 0): return false
	if data.version != 1 or data.five > 89 or data.radiance > 3 or data.shards.size() != 3: return false
	if data.santa_hat > Hat.ON or not Skins.valid(data): return false
	for count in data.shards:
		if not count is int or count < 0: return false
	for key in data.stock:
		if not key is String or not supply(key.get_slice("/",0)) or not key.get_slice("/",1).is_valid_int(): return false
		var id := StringName(key.get_slice("/",0))
		if id in CARDS and key != stock_key(id): return false
		if not data.stock[key] is int or data.stock[key] <= 0: return false
	for prize in data.history:
		if not prize is Dictionary or prize.get("stars") not in [3,4,5]: return false
		var id = prize.get("id")
		if not id is StringName or not (supply(id) or Skills.NAMES.has(id) or id in CHOICE_GROUPS or id in Skins.LIST): return false
		if id in Skins.LIST and (prize.stars != 5 or not Skins.owns(data,id)): return false
		if not prize.get("skin_pool",false) is bool: return false
		if id in CHOICE_GROUPS and prize.stars != (5 if id == CHOICE else 4): return false
	return true

static func add_tape(data: Dictionary, tapes: Dictionary, id: StringName, count: int) -> int:
	var total: int = tapes.get(id,0) + count
	tapes[id] = mini(total,Skills.thresholds(id).back())
	var extra: int = total - tapes[id]
	data.shards[Skills.group(id)] += extra
	return extra

# The first boosted pulls are 74 and 9. A five-star defers a due four-star.
static func rarity(five: int, four: int, roll: int) -> int:
	var gold := 60 + 600 * maxi(0,five - 72)
	if roll < gold: return 5
	if roll < gold + 510 + 5100 * maxi(0,four - 7): return 4
	return 3

static func _featured(data: Dictionary, rng: RandomNumberGenerator) -> bool:
	if data.choice_due:
		data.choice_due = false
		return true
	if rng.randi_range(0,1) == 0:
		data.radiance = maxi(0,data.radiance - 1)
		return true
	if data.radiance == 3 or (data.radiance == 2 and rng.randi_range(0,9) == 0):
		data.radiance = 1
		return true
	data.radiance += 1
	data.choice_due = true
	return false

static func roll(data: Dictionary, rng: RandomNumberGenerator, skins := []) -> Dictionary:
	var stars := rarity(data.five,data.four,rng.randi_range(0,9999))
	data.draws += 1
	data.five = 0 if stars == 5 else data.five + 1
	data.four = 0 if stars == 4 else data.four + 1
	if stars == 5:
		if not skins.is_empty(): return {"stars":5,"id":skins[rng.randi_range(0,skins.size()-1)]}
		if _featured(data,rng): return {"stars":5,"id":CHOICE}
		var gold: Array = Skills.RARE if rng.randi_range(0,1) == 0 else CARDS
		return {"stars":5,"id":gold[rng.randi_range(0,gold.size()-1)]}
	if stars == 4:
		# Honor an outstanding guarantee from an older save once.
		var tape: bool = data.tape_due or rng.randi_range(0,4) == 0
		data.tape_due = false
		if tape:
			if rng.randi_range(0,1) == 0: return {"stars":4,"id":COMMON_CHOICE}
			return {"stars":4,"id":Skills.UNCOMMON[rng.randi_range(0,Skills.UNCOMMON.size()-1)]}
	# Three-star prizes and an unguaranteed four-star come from the item lists, which weigh each prize.
	var pool: Array = COMMON if stars == 3 else UNCOMMON
	return {"stars":stars,"id":Draw.one(pool,Catalog.weights(pool),rng)}

static func grant(data: Dictionary, tapes: Dictionary, prize: Dictionary) -> void:
	var id: StringName = prize.id
	if id == Skins.HAT:
		data.santa_hat = Hat.OFF
	elif id in Skins.LIST:
		if not data.has("skins"): data.skins = []
		data.skins.append(id)
	elif id in CHOICE_GROUPS:
		data[VOUCHER_KEYS[CHOICE_GROUPS[id]]] += 1
	elif Skills.NAMES.has(id):
		prize.converted = add_tape(data,tapes,id,1) > 0
	else:
		var key := stock_key(id)
		data.stock[key] = data.stock.get(key,0) + 1
	data.history.append(prize)
	if data.history.size() > HISTORY: data.history.pop_front()
