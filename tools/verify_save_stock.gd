extends SceneTree

# Runs carry their own stock and scene seed. Tuning odds must never change a saved run.
const Catalog := preload("res://items/catalog.gd")
const Skills := preload("res://player/skills.gd")
const OldSaves := preload("res://factory/old_saves.gd")
const Vaults := preload("res://factory/vaults.gd")
const Remote := preload("res://items/remote.gd")
const Slots := preload("res://factory/save_slots.gd")
const State := preload("res://factory/run_state.gd")
const K9Save := preload("res://mods/k9/save_codec.gd")
const Loot := preload("res://factory_loot.gd")
const Build := preload("res://player/talent_build.gd")
const Item := Loot.Item
# Written by 0.04 (cf29093) through State.capture and Slots.write: seed 1493757781, alert 10.
# Pockets, a wall crevice, the ground and two patrols hold items. Deflated, then base64.
const LEGACY := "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"
const LEGACY_BYTES := 60188
var checks := 0
var errors := 0
# Every file this run writes starts with this. The player's own slots are never touched.
var prefix := "user://save_stock_%d_%d_" % [OS.get_process_id(), Time.get_ticks_usec()]
var faults := Faults.new()

# A script error ends its function early and reads as a refusal, so count them.
class Faults extends Logger:
	var count := 0
	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_SCRIPT: count += 1

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if ok: return
	errors += 1
	push_error("Save stock: " + label)

func describe(item: Item) -> String:
	if item == null: return "-"
	var parts := PackedStringArray([item.get_script().resource_path])
	for field in item.get_property_list():
		if not field.usage & PROPERTY_USAGE_SCRIPT_VARIABLE or field.name == "stack_members": continue
		var value: Variant = item.get(field.name)
		parts.append("%s=%s" % [field.name, value.resource_path if value is Resource else str(value)])
	return " ".join(parts) + str(item.stack_members.map(describe))

# Everything a reload must keep: item owners and the seeded scenery.
func world(stage) -> Dictionary:
	var bag = stage.player.inventory
	return {
		"boxes": stage.containers.map(func(box): return [box.position, box.kind, box.searched, box.loot.map(describe)]),
		"stock": stage.containers.map(func(box): return stage._initial_stock[box].map(describe)),
		"hands": bag._contents.map(describe), "pockets": bag.pockets.map(describe),
		"ground": stage.get_node("GroundItems").get_children().filter(func(drop): return not drop.is_queued_for_deletion()).map(func(drop): return [drop.global_position, describe(drop.item)]),
		"cargo": stage.get_node("PatrolEncounter").units.map(func(unit): return unit.cargo.map(describe)),
		"crevices": stage.crevices.map(func(site): return [site.position, site.inward, site.height, describe(site.item)]),
		"hooks": stage.player.hook_sources.map(func(hook): return [hook.position, hook.inward, hook.mount_height, hook.quality]),
		"springs": stage.mana_springs.map(func(spring): return [spring.position, spring.rolled_position, spring.grade, spring.remaining]),
		"ducts": stage.ducts.map(func(vent): return [vent.position, vent.normal, vent.other.position]),
		"locks": stage.openables.map(func(door): return door.has_lock)}

func same(before: Dictionary, after: Dictionary, label: String) -> void:
	for part in before: check(before[part] == after[part], "%s: %s changed" % [label, part])

func start(run_seed: int, points := Vector3i.ZERO):
	seed(run_seed)
	set_meta(preload("res://factory/terms.gd").DRAFT_SEED, run_seed)
	unload_current_scene()
	await process_frame
	var stage = load(ProjectSettings.get_setting_with_override("application/run/play_scene")).instantiate()
	stage.get_node("Player").build.points = points
	root.add_child(stage)
	current_scene = stage
	return stage

# Read the slot as the save menu does.
func reload(label: String):
	var record := Slots.read(1)
	check(record.has("data"), "%s: read, got %s" % [label, record.get("error", "")])
	if not record.has("data") or not Slots.load_run(self, record.data): return null
	await scene_changed
	# A refused run returns to the title screen, which clears its own error.
	await process_frame
	var loaded: bool = current_scene != null and "containers" in current_scene
	check(loaded, label + ": run refused while loading")
	return current_scene if loaded else null

func grab(stage, wanted: Callable) -> Item:
	for box in stage.containers:
		for item in box.loot:
			if not wanted.call(item): continue
			box.loot.erase(item)
			return item
	check(false, "no item to move")
	return null

func spread(stage) -> void:
	var bag = stage.player.inventory
	bag.pockets[0] = grab(stage, func(item): return item.document_id != &"")
	bag._contents[bag.Slot.LEFT_HAND] = grab(stage, func(item): return item.is_room_key())
	stage.crevices[-1].item = grab(stage, func(item): return item.supply_id in Catalog.ids("tool") and item.maximum_uses > 1)
	stage.crevices[-1].item.uses_spent = 1
	stage.get_node("PatrolEncounter").units[0].cargo.append(grab(stage, func(item): return item is Remote))
	stage._drop_item(grab(stage, func(item): return item.recording_id != &""), true)

# Every room now stocks recordings only, and in a different number of random draws.
func tilt() -> Dictionary:
	var kept := Loot.ROOM_STOCK
	var tilted := {}
	for room in kept: tilted[room] = Vector3i(100, 0, 0)
	Loot.ROOM_STOCK = tilted
	return kept

func check_weights() -> void:
	var stage = await start(893)
	var fresh := world(stage)
	spread(stage)
	var before := world(stage)
	check(Slots.write(1, State.capture(stage)), "weights: write")
	var kept := tilt()
	var tilted := world(await start(893))
	check(tilted.stock != fresh.stock, "weights: the edit must reach new runs")
	for part in ["crevices", "hooks", "springs", "ducts"]: check(tilted[part] == fresh[part], "weights: stock must not move the %s" % part)
	stage = await reload("weights")
	if stage:
		same(before, world(stage), "weights")
		check(Slots.write(1, State.capture(stage)), "weights: write again")
		stage = await reload("weights, second save")
		if stage: same(before, world(stage), "weights, second save")
	Loot.ROOM_STOCK = kept

# One of everything a box can hold.
func kinds(stage) -> Array:
	var made := Catalog.ids("tool").map(Catalog.make) + Catalog.ids("paper").map(Catalog.make)
	made += Catalog.FIELD_ITEMS.map(Catalog.make)
	made += [Catalog.make(&"watch"), Catalog.make(&"silence"), Catalog.make(&"stone")]
	made += Catalog.RECORDINGS.keys().map(func(skill): return Catalog.recording(skill, 1))
	made += [Catalog.template(&"capsule").duplicate(), Remote.new(false), Remote.new(true), Catalog.make(&"garter"),
		Catalog.make(&"orb"), Catalog.make(&"dagger"), Catalog.make(&"binding_key"), Catalog.make(&"master_key"),
		Catalog.make(&"pointed_shard"), Catalog.make(&"sharp_shard"), Catalog.make(&"needle"), Catalog.prepared_needle()]
	made += stage.card_rooms.keys().map(func(room): return Catalog.access_card(room, stage.card_rooms[room]))
	made += Vaults.ROOMS.map(func(room): return Vaults.card(room, stage.vault_seed))
	for door in stage.openables:
		if String(door.lock_kind).begins_with("room_") or String(door.lock_kind).begins_with("safe_"): made.append(Catalog.key_for("门", door.lock_kind))
	return made

# A reload builds every stocked item from its record. Nothing about it may change.
func check_kinds(dexterity: int) -> void:
	var stage = await start(11, Vector3i(0, dexterity, 0))
	var fresh := kinds(stage)
	var used := kinds(stage)
	for item in fresh + used: item.apply_pick_limit(dexterity)
	for item in used:
		item.use_once()
		if item.supply_id == &"energy_pouch": item.opened = true
		if item.relic == Catalog.Item.Relic.STONE: item.stored_mana = 7.5
		if item is Remote: item.ready_at = 60.0
	var made := fresh + used
	for i in made.size():
		var box = stage.containers[i % stage.containers.size()]
		box.loot.append(made[i])
		stage._initial_stock[box].append(made[i])
	var before := world(stage)
	check(Slots.write(1, State.capture(stage)), "kinds: write")
	stage = await reload("kinds")
	if not stage: return
	var after := world(stage)
	for i in before.stock.size():
		check(before.stock[i].size() == after.stock[i].size() and before.boxes[i][3].size() == after.boxes[i][3].size(), "kinds: box %d count" % i)
		for j in mini(before.stock[i].size(), after.stock[i].size()):
			check(before.stock[i][j] == after.stock[i][j], "kinds: dexterity %d\n %s\n %s" % [dexterity, before.stock[i][j], after.stock[i][j]])
	same(before, after, "kinds")

func arrest(stage) -> Dictionary:
	stage.reset_after_custody()
	var result := world(stage)
	result.drops = stage.drop_rng.state
	return result

# Saving before an arrest must not change what is restocked, where, or what drops next.
func check_custody() -> void:
	var stage = await start(6)
	# Advance the drop stream first. A reload seeds it afresh before restoring it.
	arrest(stage)
	spread(stage)
	stage.player.conjure_knife(2)
	stage.crevices[-2].item = stage.player.magic_knives[0]
	# A tool used up is gone, but the arrest refills the box it came from.
	var spent := grab(stage, func(item): return item.supply_id in Loot.OLD_LIMITS)
	while spent.remaining_uses > 0: spent.uses_spent += 1
	check(Slots.write(1, State.capture(stage)), "custody: write")
	var direct := [arrest(stage), arrest(stage)]
	stage = await reload("custody")
	if not stage: return
	same(direct[0], arrest(stage), "custody")
	same(direct[1], arrest(stage), "second custody")

func write_legacy() -> void:
	var bytes := Marshalls.base64_to_raw(LEGACY).decompress(LEGACY_BYTES, FileAccess.COMPRESSION_DEFLATE)
	var path := Slots.path(1)
	for version in [2,3]:
		bytes.encode_u32(4,version)
		var old := FileAccess.open(path,FileAccess.WRITE)
		old.store_buffer(bytes)
		old.close()
		check(Slots._read(path).get("incompatible",false) and FileAccess.get_file_as_bytes(path)==bytes,"reject old save generation %d without writing" % version)
	# Exercise stock reconstruction with the historical layout inside a current test record.
	bytes.encode_u32(4,Slots.LEGACY_VERSION)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()

func check_legacy() -> void:
	var old := OldSaves.new(OldSaves.FIRST_LAYOUT)
	check(Loot.rates(3,false,0,false,0,old) == Vector2i(5500,1000), "legacy: original tier three")
	check(Loot.rates(1,false,0,false,40,old) == Vector2i(5400,1500), "legacy: original danger curve")
	check(Loot.rates(1,false,0,false,100,old) == Vector2i(3000,5000), "legacy: original high danger odds")
	check(Loot.rates(1,true,0,false,0,old) == Vector2i(3000,600), "legacy: luck used the common share alone")
	check(Loot.rates(1,true,0,false,100,old) == Vector2i(3000,5000), "legacy: luck stayed inside the danger cap")
	check(old.TAPES[0].size() == 9 and &"bolt_mastery" not in old.TAPES[0], "legacy: early tapes")
	check(OldSaves.new(OldSaves.CREVICE_LAYOUT).TAPES[0].back() == &"bolt_mastery", "legacy: later tapes")
	var needle := [0,1,2,[],&"",3,"",false,&"",&"",{"needle":true}]
	var drops := [[1,Vector2.UP],[2,Vector2.ZERO],[3,Vector2.ZERO,{}],[4,Vector2.ZERO]]
	OldSaves.move_bench_needle({"records":[needle,needle.slice(0,10),needle,needle],"ground":drops},Vector2.ZERO,Vector2.RIGHT)
	check(drops.map(func(d): return d[1]) == [Vector2.UP,Vector2.ZERO,Vector2.ZERO,Vector2.RIGHT], "legacy: move only the bench needle")
	write_legacy()
	var data: Dictionary = Slots.read(1).get("data", {})
	var stage = await reload("legacy")
	if not stage: return
	# The save lists every item, so it can vouch for the replayed stock.
	var book := State.Items.new(stage)
	check(book.pool.size() > 1 and book.pool.size() <= data.items.records.size() + 1, "legacy: stock size")
	for i in range(1, book.pool.size()):
		var row: Array = data.items.records[i - 1]
		var item := book.pool[i]
		# Ids, not names: renaming an item must stay green.
		var tool: StringName = item.supply_id if item.supply_id in Catalog.ids("tool") else &""
		var saved_tool: StringName = row[10].get("tool", &"") if row.size() > 10 else &""
		check([item.uses_spent, item.quantity, item.key_for, item.tier, item.document_id, item.recording_id, tool] == [row[0], row[1], row[4], row[5], row[8], row[9], saved_tool], "legacy: item %d is %s, saved as %s" % [i, item.display_name, row[6]])
	check(stage.mana_springs.map(func(spring): return spring.rolled_position) == data.world.springs.map(func(row): return row[0]), "legacy: springs")
	check(stage.get_node("PatrolEncounter").units[0].cargo.size() == 2 and stage.player.inventory.pockets[0] != null, "legacy: carried items")
	var before := world(stage)
	check(Slots.write(1, State.capture(stage)), "legacy: write")
	var kept := tilt()
	stage = await reload("legacy, saved again")
	if stage: same(before, world(stage), "legacy, saved again")
	Loot.ROOM_STOCK = kept

# Both old and new saves must load even if current drop rates change.
func check_changed_tables() -> void:
	var kept_rows: Dictionary = Catalog._rows
	var kept_media: Array = Catalog.COMMON_MEDIA
	Catalog.COMMON_MEDIA = kept_media.duplicate(true)
	Catalog.COMMON_MEDIA[0][1] += 100
	Catalog._rows = kept_rows.duplicate(true)
	Catalog._rows[&"saw"]["weight"] += 1
	await check_legacy()
	Catalog.COMMON_MEDIA = kept_media
	Catalog._rows = kept_rows
	# A damaged old save is still reported as damaged.
	var damaged := State.capture(await start(11))
	damaged.erase("scene_seed")
	damaged.items.erase("initial")
	damaged.world.boxes[0] = 1
	Slots._write_temp(Slots.path(2), damaged)
	check(Slots.read(2).get("error") == "存档数据异常", "changed tables: damaged old save")

func check_layout() -> void:
	var data := State.capture(await start(11))
	for revision in [data.layout_revision, data.layout_revision - 1, data.layout_revision + 1, 1, str(data.layout_revision), null, float(data.layout_revision), 9223372036854775807]:
		var saved := data.duplicate(true)
		if revision == null: saved.erase("layout_revision")
		else: saved.layout_revision = revision
		Slots._write_temp(Slots.path(1), saved)
		var hash := FileAccess.get_sha256(Slots.path(1))
		var record := Slots.read(1)
		if revision is int and revision >= OldSaves.FIRST_LAYOUT and revision <= data.layout_revision: check(record.has("data"), "layout: current revision")
		else: check(record.get("error") == "存档版本不兼容" and record.get("incompatible", false), "layout: %s must be refused, got %s" % [revision, record.get("error", "data")])
		check(FileAccess.get_sha256(Slots.path(1)) == hash, "layout: reading must not touch the file")

# A run from an older layout may be replaced, keeping the old file aside. Other refused runs stay.
func check_overwrite() -> void:
	var data := State.capture(await start(11))
	var current: int = data.layout_revision
	var cases := {
		"older layout": [func(saved): saved.layout_revision = OldSaves.FIRST_LAYOUT - 1, true],
		"older layout, K9 version": [func(saved): saved.layout_revision = OldSaves.FIRST_LAYOUT - 1; saved.k9 = {"version": K9Save.VERSION + 1}, true],
		"first layout": [func(saved): saved.layout_revision = 1, true],
		"no layout": [func(saved): saved.erase("layout_revision"), true],
		"newer layout": [func(saved): saved.layout_revision = current + 1, false],
		"layout type": [func(saved): saved.layout_revision = str(current - 1), false],
		"K9 version": [func(saved): saved.k9 = {"version": K9Save.VERSION + 1}, false],
		"format version": [func(_saved): pass, false]}
	var slot := 2
	for label in cases:
		slot += 1
		var saved := data.duplicate(true)
		cases[label][0].call(saved)
		var path := Slots.path(slot)
		Slots._write_temp(path, saved)
		if label == "format version":
			var file := FileAccess.open(path, FileAccess.READ_WRITE)
			file.seek(4)
			file.store_32(Slots.VERSION + 1)
			file.close()
		var shown := Slots.read(slot)
		var kept := FileAccess.get_sha256(path)
		var replaceable: bool = cases[label][1]
		check(Slots.write(slot, data, shown) == replaceable, "overwrite: %s write" % label)
		if not replaceable:
			check(FileAccess.get_sha256(path) == kept, "overwrite: %s file changed" % label)
			continue
		check(Slots.read(slot).has("data"), "overwrite: %s new run unreadable" % label)
		var folder := path.get_base_dir()
		var aside := _aside_of(path)
		check(aside.size() == 1 and FileAccess.get_sha256(folder.path_join(aside[0])) == kept, "overwrite: %s old file lost" % label)

# Files a refused run was moved aside to, found by name in the slot's folder.
func _aside_of(path: String) -> Array:
	return Array(DirAccess.get_files_at(path.get_base_dir())).filter(func(name): return name.begins_with(path.get_file() + ".bad."))

func check_damage() -> void:
	var data := State.capture(await start(11))
	# Slot 1 keeps a backup, which would stand in for a damaged save.
	var edits := {
		"no list": func(saved): saved.items.erase("initial"),
		"no scene seed": func(saved): saved.erase("scene_seed"),
		"scene seed type": func(saved): saved.scene_seed = "1",
		"list type": func(saved): saved.items.initial = {},
		"a box short": func(saved): saved.items.initial.pop_back(),
		"row type": func(saved): saved.items.initial[0] = 1,
		"item type": func(saved): saved.items.initial[0].append("1"),
		"item zero": func(saved): saved.items.initial[0].append(0),
		"item past the end": func(saved): saved.items.initial[0].append(saved.items.records.size() + 1),
		"box type": func(saved): saved.world.boxes[0] = 1,
		"box holds an unknown item": func(saved): saved.world.boxes[0].loot.append(saved.items.records.size() + 1),
		"item listed twice": func(saved): saved.items.initial[0].append(saved.items.initial[1][0]),
		"magic knife in the stock": func(saved): saved.items.knives = [saved.items.initial[0][0]],
		"ground holds an unknown item": func(saved): saved.items.ground[0][0] = saved.items.records.size() + 1,
		"crevice holds an unknown item": func(saved): saved.items.sites[0][0] = saved.items.records.size() + 1,
		"no turret list": func(saved): saved.shift.erase("turrets"); saved.shift.erase("mount_indices"),
		"turret list type": func(saved): saved.shift.turrets = {}; saved.shift.erase("mount_indices"),
		"unknown recording": func(saved): saved.items.records.filter(func(row): return row[9] != &"")[0][9] = &"no_such_skill",
		"stack holds an unknown item": func(saved): saved.items.records[0][3] = [saved.items.records.size() + 1],
		"records short": func(saved): saved.items.records.pop_back(),
		"huge item id": func(saved): saved.items.initial[0].append(9223372036854775807),
		"k9 not a dictionary": func(saved): saved.k9 = 1,
		"k9 version not an int": func(saved): saved.k9 = {"version": "2"},
		"unknown document": func(saved): saved.items.records.filter(func(row): return row[9] == &"")[0][8] = &"no_such_file",
		"ground entry lacks a position": func(saved): saved.items.ground[0].resize(1),
		"crevice entry lacks a height": func(saved): saved.items.sites[0].resize(1)}
	check(Slots._can_restore(data), "damage: intact save")
	if not data.has("scene_seed") or not data.items.has("initial"): return check(false, "damage: save lacks the stock list")
	# A listed paper id is accepted as StringName or String, and so is an empty one of either kind.
	var legal := data.duplicate(true)
	var paper: StringName = Catalog.ids("paper")[0]
	for id: Variant in [paper, String(paper), null, "", &""]:
		legal.items.records[0][8] = id
		check(Slots._can_restore(legal), "damage: paper id %s" % var_to_str(id))
	for label in edits:
		var saved := data.duplicate(true)
		edits[label].call(saved)
		Slots._write_temp(Slots.path(2), saved)
		var kept := FileAccess.get_sha256(Slots.path(2))
		check(Slots.read(2).get("error") == "存档数据异常", "damage: " + label)
		check(FileAccess.get_sha256(Slots.path(2)) == kept, "damage: %s file changed" % label)

func run() -> void:
	OS.add_logger(faults)
	Build.Progress.profile_prefix = prefix
	Build.Progress.storage_path = prefix + "progress.cfg"
	Build.storage_path = prefix + "talents.cfg"
	await check_weights()
	for dexterity in [0, 10]: await check_kinds(dexterity)
	await check_custody()
	await check_legacy()
	await check_changed_tables()
	await check_layout()
	await check_overwrite()
	await check_damage()
	unload_current_scene()
	await create_timer(0.5).timeout
	OS.remove_logger(faults)
	check(faults.count == 0, "%d script errors" % faults.count)
	print("SAVE STOCK %d checks %d errors" % [checks, errors])
	quit(int(errors > 0))

# Runs on every quit, passed or failed.
func _finalize() -> void:
	for name in DirAccess.get_files_at("user://"):
		if name.begins_with(prefix.get_file()): DirAccess.remove_absolute("user://" + name)
