extends SceneTree

const Options := preload("res://factory/display_options.gd")
const Skins := Options.Skins
const Profile := preload("res://player/escape_progress.gd")
const Qte := preload("res://factory/qte_portrait.gd")
const B := Qte.Portrait.Body.Binding
var failures := 0
var checks := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("Health: "+label)

func _initialize() -> void:
	run.call_deferred()

func capture(label: String) -> void:
	if not OS.has_environment("HEALTH_CAPTURE"): return
	for i in 30: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_environment("HEALTH_CAPTURE").get_base_dir()+"/"+label+".png")

func run() -> void:
	Profile.profile_prefix = "user://health_%d_" % Time.get_ticks_usec()
	Options.settings_path = Profile.profile_prefix+"display.cfg"
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await scene_changed
	var toggle = current_scene.get_node("Menu/HealthMode")
	var original = current_scene.character.texture
	check(not toggle.button_pressed and Skins.NUDE_TONE in Skins.remaining({}),"default pool")
	toggle.button_pressed = true
	check(Options.healthy and current_scene.character.texture == Options.health_art(),"title cover")
	await capture("title")
	toggle.button_pressed = false
	check(current_scene.character.texture == original and not Options.healthy,"title restores")
	toggle.button_pressed = true
	Options.settings_path = Options.settings_path
	check(Options.healthy,"device preference")
	current_scene.get_node("Menu/Actions/Start").pressed.emit()
	current_scene.get_node("SaveMenu").rows[1].pressed.emit()
	await scene_changed
	await physics_frame
	await physics_frame
	var home = current_scene
	var p = home.player
	var profile: Profile = p.build.progress
	var clothes = Options.Session.current.files.wardrobe.portrait.duplicate()
	check(not Skins.owns(profile.archive,Skins.CASUAL) and Options.health_skin == Skins.CASUAL,"loan")
	check(not Options.store_option("portrait","pearl",true),"fabric unavailable")
	p.position = home.wardrobe.position + Vector2(-11,-12)
	home.interact()
	var menu = home.hub.get_child(-1)
	check(menu.current == menu.CASUAL and not menu._locked(menu.CASUAL),"loan equipped")
	check(menu.tabs.is_empty() and not menu.choices[0] and not menu.choices[2] and not menu.choices[menu.DefaultHome],"only casual")
	menu._section(true)
	menu._select(0)
	check(menu.group == 0 and menu.preview.texture == Options.health_art(),"no fabric preview")
	await capture("wardrobe")
	Options.store_option("interface","healthy",false)
	check(menu._locked(menu.CASUAL) and not Skins.owns(profile.archive,Skins.CASUAL),"loan expires on disable")
	check(not Options.store_option("portrait","home_skin",Skins.CASUAL),"loan cannot equip in normal mode")
	Options.store_option("interface","healthy",true)
	menu._close()
	await process_frame
	var next := profile.archive.duplicate(true)
	next.skin_pool = Skins.counters(next)
	next.skin_pool.five = 89
	next.skins = [Skins.OFFICE,Skins.SWIM,Skins.IRON,Skins.DEFECT]
	next.santa_hat = Profile.Pool.Hat.OFF
	check(profile._commit(next,profile.tapes,profile.credit,profile._awards,profile._tape_awards,profile._settlements,80),"setup")
	check(Skins.remaining(profile.archive) == [Skins.CASUAL],"loan remains eligible for permanent draw")
	var coins: int = profile.archive.coins
	var prizes := profile.draw_prizes(10,true)
	check(prizes.size()==1 and prizes[0].id==Skins.CASUAL and profile.archive.coins == coins-1,"ten pull stops at last eligible skin")
	check(profile.draw_prizes(1,true).is_empty() and profile.archive.coins == coins-1,"no payment for empty pool")
	home.interact()
	menu = home.hub.get_child(-1)
	Options.store_option("interface","healthy",false)
	check(not menu._locked(menu.CASUAL) and Skins.owns(Profile.new().archive,Skins.CASUAL),"drawn casual stays unlocked on disk")
	Options.store_option("interface","healthy",true)
	menu.choices[5].pressed.emit()
	check(Options.health_skin==Skins.OFFICE,"wear permanent casual")
	menu._close()
	await process_frame
	Options.restore_wardrobe()
	check(Options.health_skin==Skins.OFFICE and Options.home_skin==clothes.get("home_skin",&""),"separate preference")
	p.body.equip_binding(&"wrist",B.Kind.BELT)
	await process_frame
	var panel = home.hud.console.portrait
	panel.show_facing(p.body,&"wrist",panel.Facing.BACK)
	check(panel.figure.surface.texture==Options.health_art() and panel.figure.visible and panel.message_face()==[panel.home_outfit],"static portrait and message")
	check(not home.hud.console.portrait_flip.visible,"no flip")
	await capture("home")
	var q := Qte.new()
	home.add_child(q)
	for site in [&"wrist",&"ankle"]:
		q.present(p.body,site)
		check(not q.figure.visible and q.still.figure.surface.texture==Options.health_art(),"static QTE "+site)
	q.queue_free()
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	var hud = current_scene.get_node("Overlay/Location")
	panel = hud.console.portrait
	check(panel.showing_home_outfit() and panel.figure.surface.texture==Options.health_art(),"factory inherits casual")
	check(not hud.console.portrait_flip.visible and not hud.console.opacity_rail.visible,"no equipment controls")
	await capture("factory")
	current_scene.queue_free()
	for i in 8: await process_frame
	Options.store_option("interface","healthy",false)
	Options.restore_wardrobe()
	check(Skins.remaining(profile.archive)==[Skins.NUDE_TONE],"pool restored")
	check(Options.home_skin==clothes.get("home_skin",&"") and Options.FABRIC_VALUES[Options.fabric_style]==clothes.pearl,"wardrobe restored")
	check(Options.store_option("interface","healthy",true),"re-enable mode")
	var owned := profile.archive.duplicate(true)
	owned.skins.append(Skins.NUDE_TONE)
	owned.history.append({"id":Skins.NUDE_TONE,"stars":5,"skin_pool":true})
	check(Skins.owns(owned,Skins.NUDE_TONE) and not Skins.available(Skins.NUDE_TONE),"keep existing fabric hidden")
	var history := preload("res://factory/archive_menu.gd").new()
	history.profile.archive = owned
	history.view = history.View.HISTORY
	root.add_child(history)
	await process_frame
	var row := history.log_rows.get_child(0)
	check(row.find_children("*","TextureRect",false,false).is_empty(),"no legacy fabric thumbnail")
	for element in row.get_children():
		if element is Label: check(element.text != Skins.LIST[Skins.NUDE_TONE].name,"no legacy fabric caption")
	history.queue_free()
	await process_frame
	Options.store_option("interface","healthy",false)
	print("HEALTH ",checks," checks ",failures," failures")
	quit(int(failures>0))
