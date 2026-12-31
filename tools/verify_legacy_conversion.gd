extends SceneTree

const State := preload("res://factory/run_state.gd")
const Slots := State.Slots
const Old := Slots.Previous
const P := Slots.Progress
const Session := Slots.Session
const Build := Slots.Profiles.Build
var errors := 0
var checks := 0
var dirs := []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error("Legacy conversion: "+label)

func folder() -> String:
	var dir := "user://legacy_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	DirAccess.make_dir_absolute(dir)
	dirs.append(dir)
	P.profile_prefix = dir.path_join("g3_")
	P.storage_path = P.profile_prefix+"escape_progress.cfg"
	Build.storage_path = P.profile_prefix+"talents.cfg"
	return dir

func fixture(level: int, balance: int) -> ConfigFile:
	var cfg := ConfigFile.new()
	var archive := P.Pool.initial()
	archive.merge({"medal":90,"hard_medal":90,"medal_mode":true,"cabinet":[P.Collection.iron_suit()]})
	archive.coins = balance
	archive.stock = {"knife/1":99,"shears/2":99,"saw/1":99,"scissors/4":5,"saw/0":22}
	archive.santa_hat = 2
	archive.shards = [9,8,7]
	archive.vouchers = 10
	archive.common_vouchers = 9
	archive.five = 54
	archive.draws = 999
	cfg.set_value("escape","archive",archive)
	cfg.set_value("escape","credit",mini(P.LIMIT,(level-1)*1000+560))
	cfg.set_value("escape","tapes",{&"home":13,&"affinity":4,&"toes":2,&"miracle":6})
	cfg.set_value("escape","settlements",{"abc":{"hard":true,"danger":99}})
	cfg.set_value("escape","awards",{"abc":350})
	return cfg

func boundaries() -> void:
	var caps := [20,40,60,80,100,120,160,200]
	var levels := [5,8,11,14,17,20,23,26]
	for n in 8:
		for level in [5*n+1,5*n+5]:
			var report := {}
			var data := Old.convert_profile(fixture(level,999),report)
			var goal: int = levels[n] if level%5==0 else (1 if n==0 else levels[n-1]+1)
			check(report.level==goal and report.coins==caps[n],"band %d"%level)
			var e: Dictionary = data.profile.progress.escape
			check(e.credit==(goal-1)*1000 and e.awards.is_empty() and e.settlements.is_empty(),"reset history")
			var a: Dictionary = e.archive
			check(a.stock.get("shears/2",0)==Old.STOCK[n][2] and a.stock["knife/1"]==Old.STOCK[n][1] and a.stock["scissors/4"]==1 and a.stock["saw/0"]==Old.STOCK[n][0]-1 and not a.stock.has("saw/1"),"quality, variety and wear")
			check(a.shards==[6,4,2] and a.common_vouchers==3 and a.vouchers==1 and not a.five and not a.draws,"currency caps")
			check(e.tapes=={&"home":5,&"affinity":1,&"toes":1,&"miracle":3},"skill rank floor")
			check(a.cabinet.size()==1 and a.santa_hat==2 and not a.has("medal") and not a.has("hard_medal"),"collection without medals")
	check(Old.convert_profile(fixture(20,8),{}).profile.progress.escape.archive.coins==8,"no top up")
	var cfg := ConfigFile.new()
	cfg.set_value("escape","credit",12000)
	var minimal: Dictionary = Old.convert_profile(cfg,{}).profile.progress.escape
	check(minimal.credit==9000 and minimal.tapes.is_empty() and minimal.archive.coins==0,"early credit-only format")
	var maxed := {}
	var reduced := {}
	for group in P.Skills.GROUPS:
		for id in group:
			maxed[id] = P.Skills.thresholds(id)[2]
			reduced[id] = P.Skills.thresholds(id)[1]
	cfg.set_value("escape","tapes",maxed)
	check(Old.convert_profile(cfg,{}).profile.progress.escape.tapes==reduced,"all skills including miracle")

func boot() -> Dictionary:
	var report := {}
	check(Slots.import_profiles({},report)=="","initialization")
	return report

func longest_only() -> void:
	var dir := folder()
	var short := fixture(40,200)
	short.set_value("escape","play_seconds",32.0)
	short.save(dir.path_join("g2_escape_progress.cfg"))
	var long := fixture(10,25)
	long.set_value("escape","play_seconds",800.0)
	long.save(dir.path_join("v0.03_escape_progress.cfg"))
	var preset := fixture(35,100)
	preset.set_value("escape","play_seconds",9999.0)
	preset.save(dir.path_join("g2_escape_progress_preset.cfg"))
	var result := boot()
	check(result.number==1 and result.level==8 and result.coins==25 and Slots.read(2).is_empty(),"longest personal only")
	check(Session.duration(Slots.read(1).data.profile)==800.0,"existing cumulative time")
	dir = folder()
	short.save(dir.path_join("g2_escape_progress.cfg"))
	var embedded := Slots.Profiles.entry()
	embedded.profile.progress.escape.credit = 12000
	embedded.profile.progress.escape["play_seconds"] = 500.0
	var payload := var_to_bytes(embedded)
	var file := FileAccess.open(dir.path_join("g2_run_6.sav.bak"),FileAccess.WRITE)
	file.store_buffer(Slots.MAGIC.to_ascii_buffer())
	file.store_32(3)
	file.store_buffer(Slots._hash(payload))
	file.store_buffer(payload)
	file.close()
	check(boot().level==26 and Session.duration(Slots.read(1).data.profile)==32.0,"ignore early 0.05 run backup")

func version_gate() -> void:
	var dir := folder()
	check(boot().is_empty(),"fresh start")
	fixture(20,40).save(dir.path_join("g2_escape_progress.cfg"))
	check(boot().is_empty() and Slots.read(1).is_empty(),"same major never rescans stale files")
	var index := ConfigFile.new()
	index.load(P.profile_prefix+"rpg.cfg")
	check(index.get_value("previous","game","")==P.SAVE_GAME,"save family recorded")
	index.erase_section("previous")
	index.save(P.profile_prefix+"rpg.cfg")
	check(boot().is_empty() and Slots.read(1).is_empty(),"unversioned 0.05 index")
	index.set_value("previous","game","0.04")
	index.set_value("previous","done",true)
	index.save(P.profile_prefix+"rpg.cfg")
	check(boot().get("level")==14 and boot().is_empty(),"new major checks once")
	dir = folder()
	var wallet := fixture(10,25)
	wallet.set_value("wallet","fixed",false)
	wallet.save(dir.path_join("g2_escape_progress.cfg"))
	fixture(12,0).save(dir.path_join("v0.03_escape_progress.cfg"))
	index.save(dir.path_join("v0.03_rpg.cfg"))
	check(boot().is_empty() and Slots.read(1).is_empty(),"exclude early 0.05 profiles")
	dir = folder()
	var empty := ConfigFile.new()
	empty.set_value("escape","credit",900)
	empty.set_value("escape","play_seconds",1400)
	empty.save(dir.path_join("g2_escape_progress.cfg"))
	var coins := ConfigFile.new()
	coins.set_value("escape","credit",0)
	coins.set_value("escape","archive",P.Pool.initial().merged({"coins":1},true))
	coins.save(dir.path_join("v0.03_escape_progress.cfg"))
	check(boot().get("coins")==1,"skip longer empty save, preserve coin-only progress")
	dir = folder()
	empty.save(dir.path_join("g2_escape_progress.cfg"))
	fixture(10,25).save(dir.path_join("g2_escape_progress_preset.cfg"))
	var bad := fixture(10,25)
	bad.set_value("escape","credit",-1)
	bad.save(dir.path_join("v0.03_escape_progress.cfg"))
	change_scene_to_file("res://factory/title_screen.tscn")
	await scene_changed
	await process_frame
	check(not current_scene.has_node("Conversion") and current_scene.get_node("Menu").visible and Slots.read(1).is_empty(),"no usable save opens title silently")

func conflicts() -> void:
	var path := folder().path_join("v0.03_escape_progress.cfg")
	check(fixture(20,50).save(path)==OK,"revision profile")
	for i in range(1,24): check(Slots.write(i,Slots.Profiles.entry(),{}),"fill %s"%i)
	var first := Slots.read(1)
	var report := boot()
	check(report.get("number")==24 and report.replaced and Slots.read(24).data.slot==0,"replace untouched preset only")
	check(Slots.same_revision(first,Slots.read(1)) and boot().is_empty(),"preserve player slots")
	path = folder().path_join("g2_escape_progress.cfg")
	for i in range(1,25): check(Slots.write(i,Slots.Profiles.entry(),{}),"fill all %s"%i)
	var index := ConfigFile.new()
	index.set_value("sources","1","")
	index.set_value("previous","game","0.04")
	index.save(P.profile_prefix+"rpg.cfg")
	fixture(16,22).save(path)
	var last := Slots.read(24)
	check(boot().get("full",false) and Slots.same_revision(last,Slots.read(24)),"never overwrite personal slot 24")
	check(Slots.erase(7,Slots.read(7),Slots.deletion_revision(7)).is_empty() and boot().number==7,"retry after freeing slot")
	check(Slots.erase(7,Slots.read(7),Slots.deletion_revision(7)).is_empty() and boot().is_empty() and Slots.read(7).is_empty(),"no resurrection")
	path = folder().path_join("g2_escape_progress.cfg")
	var broken := fixture(7,30)
	broken.set_value("escape","credit",-1)
	broken.save(path)
	check(boot().is_empty() and Slots.read(1).is_empty(),"invalid profile")
	path = folder().path_join("g2_escape_progress.cfg")
	fixture(7,12).save(path)
	var converted := boot()
	check(converted.number==1 and Slots.read(1).data.profile.progress.escape.archive.coins==12,"valid previous profile")
	index.load(P.profile_prefix+"rpg.cfg")
	index.erase_section("previous")
	index.set_value("previous","pending",converted)
	index.save(P.profile_prefix+"rpg.cfg")
	check(boot()==converted and boot().is_empty() and Slots.read(2).is_empty(),"recover interrupted index commit once")

func run() -> void:
	folder()
	boundaries()
	longest_only()
	await version_gate()
	conflicts()
	var src := folder().path_join("g2_escape_progress.cfg")
	fixture(40,520).save(src)
	var hash_before := FileAccess.get_sha256(src)
	for i in range(1,6): check(Slots.write(i,Slots.Profiles.entry(),{}),"player slot")
	DirAccess.rename_absolute(Slots.path(1),Slots.path(1)+".bak")
	change_scene_to_file("res://factory/title_screen.tscn")
	await scene_changed
	await process_frame
	check(current_scene.has_node("Conversion") and not current_scene.get_node("Menu").visible,"modal on title")
	check(FileAccess.get_sha256(src)==hash_before and Slots.read(1).has("backup") and Slots.read(24).data.slot==1,"keep originals, backups and preset")
	if DisplayServer.get_name() != "headless":
		await create_timer(.7).timeout
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("TEMP").path_join("legacy-notice.png"))
	current_scene.get_node("Conversion").find_child("Browse",true,false).pressed.emit()
	var menu := current_scene.get_node("SaveMenu")
	check(menu.page==1 and menu.rows[5].has_focus(),"open at converted slot")
	menu.rows[5].pressed.emit()
	await scene_changed
	await physics_frame
	var player: P = current_scene.player.build.progress
	check(Session.current.number==6 and player.level==26 and player.budget==37 and current_scene.player.build.points==Vector3i.ZERO,"playable bedroom")
	check(player.best_danger()==0 and player.best_danger(true)==0 and player.medal_limit()==0 and player.medal_limit(true)==0,"medals reset")
	check(player.archive.coins==200 and not player.opening_locked(),"legitimate opening balance")
	check(Session.duration(Slots.read(6).data.profile)==0.0,"no retroactive clock")
	var time_before: float = Session.current.play_seconds
	for i in 5: await physics_frame
	var elapsed: float = Session.current.play_seconds
	check(elapsed > time_before and elapsed-time_before < 0.15,"home clock once per tick")
	paused = true
	for i in 5: await physics_frame
	check(Session.current.play_seconds==elapsed,"paused clock")
	paused = false
	check(player.draw_prizes(1).size()==1 and player.archive.coins==199 and not player.opening_locked(),"legitimate spending")
	check(Session.duration(Slots.read(6).data.profile)>=elapsed,"draw saves elapsed time")
	check(Slots.checkpoint(8,State.capture(current_scene),{}),"save as sibling")
	player.archive.coins += 10
	check(Slots.checkpoint(8,State.capture(current_scene),Slots.read(8)) and player.opening_locked(),"flag edit before next frame")
	for number in [6,8,2,6]:
		var record := Slots.read(number)
		check(Slots.load_run(self,record.data,number,record),"restore")
		await scene_changed
		await physics_frame
		var p := P.new()
		check(Session.current.play_seconds>=Session.duration(record.data.profile),"restore clock")
		check(p.opening_locked()==(number==8) and p.archive.coins=={2:0,6:199,8:209}[number],"per-save ledger %s"%number)
	change_scene_to_file("res://factory/title_screen.tscn")
	await scene_changed
	check(not current_scene.has_node("Conversion") and Slots.read(7).is_empty(),"no duplicate notice")
	unload_current_scene()
	await create_timer(.4).timeout
	for dir in dirs:
		for file in DirAccess.get_files_at(dir): DirAccess.remove_absolute(dir.path_join(file))
		DirAccess.remove_absolute(dir)
	print("LEGACY CONVERSION ",checks," checks ",errors," errors")
	quit(int(errors>0))
