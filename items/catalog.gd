extends RefCounted

# The game reads items.json only here, and builds items only here. Ids are save keys, so never rename them.
# Which rooms hold a tool or paper is written in rooms.json. Returned lists are read-only, made items are new copies.
# Recordings come from the skill list, keys and cards from rooms and doors, so none of those have rows.
const TableData := preload("res://factory/table_data.gd")
const Rooms := preload("res://factory/rooms.gd")
const Item := preload("res://items/item.gd")
const Skills := preload("res://player/skills.gd")
const Card := preload("res://items/exit_keycard.tres")
const Key := preload("res://items/cell_door_key.tres")
const BindingKey := preload("res://items/restraint_key.tres")
const Papers := [preload("res://items/file_silver.svg"), preload("res://items/file_azure.svg"), preload("res://items/file_gold.svg")]
const Tapes := [preload("res://items/tape_silver.svg"), preload("res://items/tape_azure.svg"), preload("res://items/tape_gold.svg")]
# Room cards the stash can hold.
const CARDS := [&"access_档案室", &"access_监控室"]
const LEGACY_RECORDINGS := {&"punch":"近身打", &"kick":"飞踢"}
# Behaviour stays in code; the table only describes these.
const RELICS := {&"orb":Item.Relic.ORB, &"dagger":Item.Relic.DAGGER,
	&"silence":Item.Relic.SILENCE, &"watch":Item.Relic.WATCH, &"stone":Item.Relic.STONE}
const CLEANSERS := [&"clarity_white", &"clarity_blue", &"clarity_gold"]
const MIRROR := &"clarity_mirror"
const FIELD_ITEMS := CLEANSERS + [MIRROR, &"energy_pouch", &"screwdriver", &"door_wedge", &"grip_mat", &"magnet_hook"]
const SHARDS := [&"pointed_shard", &"sharp_shard"]
# The table counts in hundredths of a percent; every draw still rolls whole percents.
const PERCENT := 100

static var _table := TableData.read("res://items/items.json")
static var _rows := _keyed(_table.get("items", {}))
static var _art := _load_art()
static var _lists := _room_lists()
static var _homes := _room_homes()
static var RECORDINGS := _recording_names()
const TAPES := [Skills.COMMON,Skills.UNCOMMON,Skills.RARE]
static var VIDEO_END: int = _table.chances.bands.tape / PERCENT
static var MEDIA_END: int = VIDEO_END + _table.chances.bands.paper / PERCENT
static var TOOL_START: int = MEDIA_END + _table.chances.bands.general / PERCENT
# Random slots and fixed placements, per box tier then rarity.
static var ODDS := _percent(_table.chances.rarity)
static var MAX_ODDS := _percent(_table.chances.rarity_max)
static var PLACEMENT_WEIGHTS := _percent(_table.chances.placement)
# Extra common media: [alert, paper, tape] points in ten-thousandths, straight lines between them.
static var COMMON_MEDIA: Array = _table.chances.common_media

# Independent chances for a common document and a common recording at this alert, from the points
# above: each point gives its own row, zero past the last one.
static func common_media(alert: int, steps: Array = COMMON_MEDIA) -> Vector2:
	for i in range(1, steps.size()):
		var high: Array = steps[i]
		if alert >= high[0]: continue
		var low: Array = steps[i-1]
		var from := _media_point(low)
		var to := _media_point(high)
		var span := float(high[0] - low[0])
		# Scaling what is left, not lerping, keeps a fall to zero bit-identical to 0.04.
		if to == Vector2.ZERO: return from * (high[0] - maxi(low[0], alert)) / span
		return from.lerp(to, maxi(0, alert - low[0]) / span)
	return Vector2.ZERO

static func _media_point(step: Array) -> Vector2:
	return Vector2(step[1] / 10000.0, step[2] / 10000.0)

# Ids of one kind, in file order.
static func ids(kind: String) -> Array:
	return _read_only(_rows.keys().filter(func(id): return _rows[id].kind == kind))

# Star pool prizes of one rarity, in list order.
static func pool(rarity: int) -> Array:
	var listed: Array = _table.get("star_pool", []).map(func(id): return StringName(id))
	return _read_only(listed.filter(func(id): return _rows[id].rarity == rarity))

static func rarity(id: StringName) -> int:
	return int(_rows[id].rarity)

# A room's own tools or papers of one rarity, in the room's order.
static func local(kind: String, room: String, rarity: int) -> Array:
	return _read_only(_lists.get(room, {}).get(kind, []).filter(func(id): return _rows[id].rarity == rarity))

static func rooms_of(id: StringName) -> Array:
	return _homes.get(id, _read_only([]))

static func weights(list: Array) -> Array:
	return _read_only(list.map(_weight))

# Name the missing row before the read fails, so the error points at it.
static func _weight(id: StringName) -> Variant:
	var row: Dictionary = _rows[id]
	if not row.has("weight"): push_error("items.json: %s 缺少 weight" % id)
	return row.weight

# The general item covering this point of the general band, empty past the last share.
static func general_at(rarity: int, offset: int) -> StringName:
	if offset < 0: return &""
	for id: StringName in _rows:
		var row: Dictionary = _rows[id]
		if row.kind != "general" or row.rarity != rarity: continue
		offset -= row.share / PERCENT
		if offset < 0: return id
	return &""

# At most one of each per run.
static func once(id: StringName) -> bool:
	return _rows.get(id, {}).get("once", false)

# Whether the stash, the star pool and saves may name this id.
static func stocks(id: StringName) -> bool:
	if id in CARDS or id == &"master_key": return true
	var kind: String = _rows.get(id, {}).get("kind", "")
	return kind == "tool" or (kind == "general" and not once(id))

static func supply(id: StringName) -> Item:
	return make(id) if stocks(id) else null

static func template(id: StringName) -> Item:
	return _art.get(id, {}).get("base")

static func make(id: StringName) -> Item:
	if id in CARDS: return _stash_card(id)
	if not _rows.has(id): return null
	var row: Dictionary = _rows[id]
	var art: Dictionary = _art[id]
	var item: Item = art.base.duplicate() if art.has("base") else Item.new()
	if row.has("name"): item.display_name = row.name
	if art.has("icon"): item.icon = art.icon
	if art.has("model"): item.inspect_model = art.model
	if row.has("note"): item.inspection_note = _filled(row.note)
	if row.has("uses"): item.maximum_uses = row.uses
	if row.has("effect"): item.effect_fraction = row.effect
	if row.has("time"): item.use_time_factor = row.time
	item.rarity = row.rarity as Item.Rarity
	item.tier = row.rarity
	match row.kind:
		"tool":
			item.supply_id = id
			item.stock_rooms = rooms_of(id)
		"paper":
			item.document_id = id
			item.stock_rooms = rooms_of(id)
			item.installable = false
		"general":
			if not once(id): item.supply_id = id
	if id in FIELD_ITEMS:
		item.supply_id = id
		item.installable = false
		item.reusable = id not in [MIRROR, &"energy_pouch"] and id not in CLEANSERS
		item.pixel_inspection = true
	if RELICS.has(id):
		item.pixel_inspection = id in [&"silence", &"watch", &"stone"]
		item.relic = RELICS[id]
		item.reusable = true
		item.installable = false
	if id in SHARDS:
		item.is_shard = true
		item.inspection_note = "基础切割效果 %d%%，每次消耗 1 片。" % roundi(item.effect_fraction*100)
		if item.rarity == Item.Rarity.RARE: item.inspection_note += "可刺破Ⅱ型拘束衣的手部。"
	if id == &"garter":
		item.is_garter = true
		item.installable = false
		item.reusable = true
	if id == &"master_key":
		item.supply_id = id
		item.key_for = &""
	return item

# The shard the table gives this rarity, or null.
static func shard(rarity: int) -> Item:
	for id: StringName in SHARDS:
		if _rows[id].rarity == rarity: return make(id)
	return null

# The relic of this kind, from RELICS.
static func relic(kind: int) -> Item:
	return make(RELICS.find_key(kind))

# The needle from the early-preparation gift works once.
static func prepared_needle() -> Item:
	var item := make(&"needle")
	item.reusable = false
	item.maximum_uses = 1
	return item

# Untyped: a damaged save can hold any value here.
static func known_recording(id: Variant) -> bool:
	return RECORDINGS.has(id) or LEGACY_RECORDINGS.has(id)

static func recording(skill: StringName, level: int) -> Item:
	assert(known_recording(skill), "unknown recording " + skill)
	var item := Item.new()
	item.recording_id = skill
	var known := RECORDINGS.has(skill)
	if known: level = Skills.group(skill)+1
	item.tier = level
	item.rarity = level as Item.Rarity
	if known:
		item.display_name = "%s录像带" % RECORDINGS[skill]
		item.inspect_model = load("res://items/models/gear/video_%s.glb" % skill)
	else:
		item.display_name = "%s录像带·%d级" % [LEGACY_RECORDINGS[skill],level]
	item.icon = Tapes[item.rarity-1]
	item.installable = false
	return item

static func access_card(room: String, code: StringName) -> Item:
	var card: Item = Card.duplicate()
	card.tier = 3 if room == Rooms.GATE else 2
	card.display_name = room+"钥匙卡"
	card.inspection_note = ""
	card.key_for = code
	match code:
		&"access_监控室": card.inspect_model = preload("res://items/models/gear/access_monitor.glb")
		&"access_档案室": card.inspect_model = preload("res://items/models/gear/access_archive.glb")
	return card

static func key_for(label: String, lock_id: StringName) -> Item:
	var key: Item = Key.duplicate()
	key.display_name = label+"钥匙"
	key.key_for = lock_id
	if String(lock_id).begins_with("safe_"):
		key.inspect_model = preload("res://items/models/gear/safe_key.glb")
	key.inspection_note = ""
	return key

static func _stash_card(id: StringName) -> Item:
	var card := access_card(String(id).trim_prefix("access_"), id)
	card.rarity = Item.Rarity.RARE
	card.icon = preload("res://items/star_archive.svg") if id == &"access_档案室" else preload("res://items/star_monitor.svg")
	return card

# Numbers that belong to the player script are filled in, not copied into the table.
static func _filled(note: String) -> String:
	if "{" not in note: return note
	var actor: GDScript = load("res://player/player.gd")
	return note.format({"dagger_cooldown":int(actor.DAGGER_COOLDOWN), "hit_lock":int(actor.HIT_LOCK_SECONDS)})

static func _keyed(rows: Dictionary) -> Dictionary:
	var keyed := {}
	for id: String in rows: keyed[StringName(id)] = rows[id]
	keyed.make_read_only()
	return keyed

# Templates, icons and models are loaded once and held.
static func _load_art() -> Dictionary:
	var art := {}
	for id: StringName in _rows:
		var row: Dictionary = _rows[id]
		var held := {}
		if row.has("base"): held.base = load("res://items/%s.tres" % row.base)
		if row.has("icon"): held.icon = load("res://items/" + row.icon)
		elif row.kind == "paper": held.icon = Papers[row.rarity-1]
		var model: String = row.get("model", "doc_%s.glb" % id if row.kind == "paper" else "")
		if model: held.model = load("res://items/models/gear/" + model)
		art[id] = held
	return art

static func _room_lists() -> Dictionary:
	var lists := {}
	for room: String in Rooms.with("stock"):
		var info := Rooms.info(room)
		lists[room] = {"tool":info.get("tools", []).map(func(id): return StringName(id)),
			"paper":info.get("papers", []).map(func(id): return StringName(id))}
	return lists

static func _room_homes() -> Dictionary:
	var homes := {}
	for room: String in _lists:
		for id: StringName in _lists[room].tool + _lists[room].paper:
			if not homes.has(id): homes[id] = []
			homes[id].append(room)
	for id in homes: homes[id].make_read_only()
	return homes

static func _percent(rows: Array) -> Array:
	return _read_only(rows.map(func(row): return _read_only(row.map(func(value): return value / PERCENT))))

static func _recording_names() -> Dictionary:
	var names := {}
	for id in Skills.COMMON + Skills.UNCOMMON + Skills.RARE:
		names[id] = Skills.NAMES[id]
	names.make_read_only()
	return names

static func _read_only(list: Array) -> Array:
	list.make_read_only()
	return list
