extends "res://tools/verify_rpg_saves.gd"

const Pool := Progress.Pool
const Cache := Progress.DrawCache

func rewards(profile: Progress) -> Dictionary:
	var state := profile.archive.duplicate(true)
	# Revisions count successful transactions, not individual draws.
	state.erase("revision")
	return {"archive":state,"tapes":profile.tapes}

func pages() -> void:
	var line := "0123456789abcdef0123456789abcdef"
	var cache := Cache.new(Progress.profile_prefix,line)
	var initial := Pool.initial()
	initial.five = 89
	initial.four = 9
	initial.choice_due = true
	initial.tape_due = true
	var state := initial.duplicate(true)
	var raw := []
	var tapes := {}
	for i in 270:
		var prize := cache.pull(state)
		raw.append(prize.duplicate())
		Pool.grant(state,tapes,prize)
	cache.flush()
	check(raw[0].id==Pool.CHOICE and raw[1].stars==4,"gold, deferred purple and guarantees")
	check(state.history.size()==Pool.HISTORY and state.draws==270,"history is bounded independently")
	var repeat := Cache.new(Progress.profile_prefix,line)
	var replay := initial.duplicate(true)
	var matched := true
	var replay_tapes := {}
	for prize in raw:
		var next := repeat.pull(replay)
		if next!=prize: matched = false
		Pool.grant(replay,replay_tapes,next)
	check(matched and repeat._dirty.is_empty(),"all pages served from disk including draws older than history")
	check(replay==state and tapes==replay_tapes,"pity, counter and grant replay exactly")
	var damaged := FileAccess.open(cache._path(0),FileAccess.WRITE)
	damaged.store_8(0)
	damaged.close()
	DirAccess.remove_absolute(cache._path(1))
	repeat = Cache.new(Progress.profile_prefix,line)
	replay = initial.duplicate(true)
	for prize in raw:
		if repeat.pull(replay)!=prize: matched = false
	check(matched and repeat._dirty.size()==2,"missing and damaged cache pages reproduce previous rolls")
	repeat.flush()
	var full := {}
	for id in Pool.Skills.UNCOMMON: full[id] = Pool.Skills.thresholds(id).back()
	for id in Pool.Skills.RARE: full[id] = Pool.Skills.thresholds(id).back()
	replay = initial.duplicate(true)
	var converted := 0
	for i in raw.size():
		var prize := repeat.pull(replay)
		Pool.grant(replay,full,prize)
		if prize.get("converted",false): converted += 1
	check(converted>0 and replay.shards[1]+replay.shards[2]==converted,"conversion uses local tape levels")

func run() -> void:
	var folder := "user://draw_test_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	DirAccess.make_dir_absolute(folder)
	Progress.profile_prefix = folder.path_join("g3_")
	Progress.storage_path = Progress.profile_prefix+"escape_progress.cfg"
	Build.storage_path = Progress.profile_prefix+"talents.cfg"
	pages()
	var start := Slots.Profiles.entry(1)
	var other := Slots.Profiles.entry(1)
	var lineage: String = start.profile.progress.escape.archive.draw_id
	check(lineage!=other.profile.progress.escape.archive.draw_id,"independent games have separate result caches")
	check(Slots.write(24,start) and Slots.write(3,other),"save independent games")
	await restore(24)
	var home = current_scene
	check(Slots.save_auto(State.capture(home)),"automatic snapshot before first pull")
	check(Slots.checkpoint(2,State.capture(home),{}),"manual branch before first pull")
	var before := Slots.read(Slots.AUTO)
	home.hub.pool()
	var pool = home.hub.get_child(-1)
	pool._pull(10)
	var ten: Array = pool.results.duplicate(true)
	var manual := Slots.read(2)
	var expected := rewards(Progress.new())
	check(ten.size()==10 and expected.archive.coins==70,"real pool saved ten before reveal")
	check(Slots.same_revision(before,Slots.read(Slots.AUTO)),"manual draw leaves automatic snapshot intact")
	await restore(Slots.AUTO)
	var player := Progress.new()
	check(player.archive.draw_id==lineage and player.archive.coins==80 and player.archive.draws==0,"automatic balances remain local")
	var singles := []
	for i in 10: singles.append_array(player.draw_prizes(1))
	check(ten==singles and rewards(player)==expected,"manual ten equals ten automatic singles")
	check(Slots.same_revision(manual,Slots.read(2)),"automatic payment leaves manual slot intact")
	var next_ten := player.draw_prizes(10)
	var expected20 := rewards(player)
	var auto := Slots.read(Slots.AUTO)
	check(next_ten.size()==10 and auto.data.profile.progress.escape.archive.draws==20,"automatic branch advances first")
	await restore(24)
	home = current_scene
	check(Slots.checkpoint(4,State.capture(home),{}),"fork original to manual 04")
	player = Progress.new()
	var mixed := []
	for i in 5: mixed.append_array(player.draw_prizes(1))
	mixed.append_array(player.draw_prizes(10))
	for i in 5: mixed.append_array(player.draw_prizes(1))
	check(mixed==ten+next_ten and rewards(player)==expected20,"mixed batches match automatic and manual history by index")
	check(Slots.same_revision(auto,Slots.read(Slots.AUTO)) and Slots.same_revision(manual,Slots.read(2)),"siblings not rewritten")
	var path := Cache.new(Progress.profile_prefix,lineage)._path(0)
	var hash_before := FileAccess.get_sha256(path)
	var wallet := rewards(player)
	check(Slots.write(4,other) and player.draw_prizes(10).is_empty(),"revision conflict rejects charge")
	check(rewards(player)==wallet and FileAccess.get_sha256(path)==hash_before,"failed charge does not publish results")
	await restore(3)
	player = Progress.new()
	check(player.archive.draws==0 and player.archive.coins==80 and player.draw_prizes(1).size()==1,"independent progress")
	check(FileAccess.get_sha256(path)==hash_before,"another game cannot update this cache")
	var legacy := Slots.Profiles.entry(1)
	legacy.profile.progress.escape.archive.erase("draw_id")
	check(Slots.write(7,legacy),"pre-cache saves accepted")
	await restore(7)
	check(Slots.checkpoint(8,State.capture(current_scene),{}),"save legacy branch")
	var first := Progress.new().draw_prizes(10)
	await restore(7)
	check(first.size()==10 and Progress.new().draw_prizes(10)==first,"legacy snapshot keeps identity after Save As")
	var skin_game := Slots.Profiles.entry(1)
	var archive: Dictionary = skin_game.profile.progress.escape.archive
	archive.skin_pool = Pool.Skins.counters(archive)
	archive.skin_pool.five = 89
	check(Slots.write(9,skin_game),"seed skin RPG save")
	await restore(9)
	check(Progress.new().select_skin_up(Pool.Skins.SWIM),"persist UP in RPG slot")
	check(Slots.checkpoint(10,State.capture(current_scene),{}),"fork skin draw")
	var skin_ten := Progress.new().draw_prizes(10,true)
	var skin_state := rewards(Progress.new())
	check(skin_ten.size()==10 and skin_ten[0].id in Pool.Skins.LIST and skin_state.archive.draws==0,"skin banner independent")
	await restore(10)
	check(rewards(Progress.new())==skin_state,"skin ownership and pity on disk")
	await restore(9)
	player = Progress.new()
	check(Pool.Skins.target(player.archive.skin_pool)==Pool.Skins.SWIM,"original slot retains selected UP")
	var skin_singles := []
	for i in 10: skin_singles.append_array(player.draw_prizes(1,true))
	check(skin_singles==skin_ten and rewards(player)==skin_state,"skin pool replay across sibling saves")
	check(Slots.write(9,other) and player.draw_prizes(10,true).is_empty() and rewards(player)==skin_state,"skin conflict rolls back wallet and pity")
	unload_current_scene()
	await create_timer(.4).timeout
	for name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)
	print("DRAW CACHE ",checks," checks ",errors," errors")
	quit(int(errors>0))
