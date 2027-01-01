extends SceneTree

const Build := preload("res://player/talent_build.gd")
const Profile := Build.Progress
const Collection := Profile.Collection
const B := Collection.B
const Passage := preload("res://factory/scene_passage.gd")
const Room := preload("res://pixel_top/residence/fitting_room.gd")
var failures := 0
var checks := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("Gate collection: "+message)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	Profile.profile_prefix = "user://gate_test_%d_" % Time.get_ticks_usec()
	Profile.storage_path = Profile.profile_prefix+"progress.cfg"
	Build.storage_path = Profile.profile_prefix+"build.cfg"
	set_meta(Room.State.Terms.DRAFT_SEED,45792)
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	var stage = current_scene
	var body: Room.Body = stage.player.body
	var profile: Profile = stage.player.build.progress
	check(not stage.debug_factory and profile.cabinet().is_empty(),"normal run")
	body.equip_binding(&"above_knee",B.Kind.BELT,false,true,true)
	body.equip_binding(&"below_knee",B.Kind.BELT,false,false,true)
	body.equip_binding(&"ankle",B.Kind.BELT)
	var advanced := Collection.pattern(&"above_knee",body.binding_at(&"above_knee"))
	var plain := Collection.pattern(&"ankle",body.binding_at(&"ankle"))
	check(advanced.level==3 and plain.level==2 and body.binding_at(&"above_knee").has_lock,"two grades and a lock")
	var before := Room.State._actor(stage.player)
	stage._finish_escape()
	var report = stage.report
	check(report.saved and report.visible,"gate settlement saved")
	check(profile.cabinet().count(advanced)==1 and profile.cabinet().count(plain)==1,"two grades, one pattern per grade")
	check(not profile.cabinet().has(Collection.iron_suit()),"no boss reward")
	check(Room.State._actor(stage.player).wear==before.wear,"snapshot leaves the loadout intact")
	var saved := profile.cabinet().duplicate(true)
	check(Collection.valid(saved) and Profile.new().cabinet()==saved,"valid persisted collection")
	report._save()
	check(profile.cabinet()==saved,"retry is idempotent")
	report.home.pressed.emit()
	if DisplayServer.get_name() != "headless":
		for frame in 480:
			await process_frame
			if current_scene != stage: break
			if frame == 40:
				var journey = root.get_child(-1).get_child(-1)
				check(journey is Passage.Journey and journey.lines==Passage.Journey.RETURN,"four-stage journey")
			if frame in [40,135,230,325] and OS.has_environment("GATE_CAPTURE"):
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(OS.get_environment("GATE_CAPTURE")+"/gate%d.png" % frame)
	if current_scene == stage or not current_scene: await scene_changed
	await physics_frame
	var home = current_scene
	check(home.player.body.at_home and not home.player.body.has_bindings(),"home unbound")
	check(home.player.build.progress.cabinet()==saved,"same collection at home")
	home.hub.cabinet()
	var fitting = home.hub.get_child(-1).fitting
	check(fitting.try_on(&"above_knee",advanced) and not fitting.model.binding_at(&"above_knee").has_lock,"can re-equip unlocked style")
	unload_current_scene()
	for i in 8: await process_frame
	print("GATE COLLECTION ",checks," checks ",failures," failures")
	quit(int(failures>0))
