extends "res://tools/k9/k9_suite.gd"
const T=preload("res://mods/k9/equipment.gd").Terms
const Gear=preload("res://mods/k9/equipment.gd")
const Rules=preload("res://mods/k9/portrait_rules.gd")
const End=preload("res://mods/k9/ending.gd")
const F=&"armbinder"
const H=&"thigh_root"
const G=&"mouth"

func _init():
	if OS.get_environment("K9_TEST_SAVE") != "isolated" or not OS.get_user_data_dir().contains("test-k9-gear"):
		quit(2)
		return
	run.call_deferred()

func frames(n):
	for i in n: await process_frame

func fixture(name,w=560,h=792):
	var bitmap=Image.create(w,h,false,Image.FORMAT_RGBA8)
	bitmap.fill(Color("#844bc6"))
	assert(bitmap.save_png("user://"+name)==OK)

func click(control):
	for down in [true,false]:
		var event=InputEventMouseButton.new()
		event.button_index=1
		event.position=control.get_global_transform_with_canvas()*(control.size/2)
		event.pressed=down
		root.push_input(event,true)
		await frames(2)

# Exercise the packaged PNGs before switching to synthetic fixtures.
func check_packaged(actor,card,panel):
	var b=actor.body
	var original_pose=actor.posture
	# No artwork is distributed in the repository. Keep the same 16 checks.
	if not FileAccess.file_exists(Rules.Root+"crawl_front_both_tail.png"):
		DirAccess.make_dir_recursive_absolute("user://rc1")
		for suffix in ["","_gag","_blind","_gag_blind"]:
			fixture("rc1/crawl_front_both_tail"+suffix+".png",1732,976)
		card.directory="user://rc1/"
		card.cache.clear()
		card.last={}
		print("K9 PORTRAIT SOURCE fixtures")
	else:
		print("K9 PORTRAIT SOURCE local")
	for mask in [0,2,3,1]:
		for slot in [G,&"eyes"]:
			if b.is_worn(slot): assert(b.remove_binding(slot))
		if mask&1: b.equip_binding(G,Gear.B.Kind.HARNESS_GAG,true)
		if mask&2: b.equip_binding(&"eyes",Gear.B.Kind.BLINDFOLD)
		var expected="crawl_front_both_tail"+["","_gag","_blind","_gag_blind"][mask]+".png"
		for i in 4:
			actor.posture=[actor.Posture.SITTING,actor.Posture.CROUCHING,actor.Posture.SUPINE,actor.Posture.SUPINE][i]
			actor.k9_prone=i==3
			card.refresh()
			assert(card.selected==expected and card.visible)
			assert(card.art.texture.get_size()==Vector2(1732,976))
	actor.k9_prone=false
	actor.posture=original_pose
	var facing=panel.portrait_facing
	panel.portrait_facing=2
	card.refresh()
	assert(not card.visible and not card.art.texture)
	panel.portrait_facing=facing
	card.refresh()
	print("K9 PACKAGED ART PASS 16")

func run():
	root.size=Vector2i(1280,720)
	set_meta(T.PENDING,{"k9_mode":3})
	set_meta(T.DRAFT_SEED,701)
	change_scene_to_file("res://factory.tscn")
	for i in 6: await process_frame
	var s=current_scene
	var p=s.get_node("PatrolEncounter")
	var a=s.player
	var g=s.exit_gate
	var panel=s.get_node("Overlay/Location/CommandPanel")
	var card=panel.portrait.get_node("K9Portrait")
	var b=a.body
	var base="kneel_front_both_tail.png"
	var special="kneel_front_both_tail_special.png"
	assert(card.last.paths==[special,base])
	card.directory="user://"
	card.cache.clear()
	card.last={}
	card.refresh()
	assert(not card.visible and panel.portrait.visible)
	fixture(base)
	fixture(special,866,488)
	fixture("kneel_back_both_tail.png",1120,1584)
	fixture("crawl_front_both_tail.png",866,488)
	card.cache.clear()
	card.last={}
	card.refresh()
	await frames(6)
	assert(card.selected==base and card.visible)
	for size in [Vector2i(1280,720),Vector2i(1440,900),Vector2i(1920,1080),Vector2i(1024,768),Vector2i(2560,1080)]:
		root.size=size
		await frames(8)
		assert(card.get_global_rect().is_equal_approx(panel.portrait.get_global_rect()))
		assert(not card.get_global_rect().intersects(panel.portrait_flip.get_global_rect()))
		assert(card.art.size.x>0 and card.art.size.y>0)
		await click(card)
		assert(card.magnifier.visible and card.zoom.texture==card.art.texture)
		await click(card.shade)
		assert(not card.magnifier.visible)
	await click(card)
	var esc=InputEventKey.new()
	esc.keycode=KEY_ESCAPE
	esc.pressed=true
	root.push_input(esc,true)
	esc.pressed=false
	root.push_input(esc,true)
	await frames(3)
	assert(not card.magnifier.visible and not paused and not a.menu_paused)
	await click(panel.portrait_flip)
	await frames(15)
	assert(card.selected=="kneel_back_both_tail.png")
	await click(panel.portrait_flip)
	await frames(15)
	assert(card.selected==base)
	fixture(special)
	card.cache.clear()
	a.posture=a.Posture.SUPINE
	card.refresh()
	assert(card.selected=="crawl_front_both_tail.png")
	a.k9_prone=true
	card.refresh()
	assert(card.selected=="crawl_front_both_tail.png" and card.visible)
	a.k9_prone=false
	a.posture=a.Posture.SITTING
	card.refresh()
	assert(card.selected==special)
	b.miracle_rank=2
	card.refresh()
	assert(not card.visible and not card.magnifier.visible)
	b.miracle_rank=0
	print("K9 PORTRAIT UI PASS 5")
	var found={}
	for slot in b.egg_slots():
		if b.binding_at(slot).kind==Gear.B.Kind.K9_TAIL: assert(b.remove_binding(slot))
	for slot in [F,H]: assert(b.remove_binding(slot))
	assert(Rules.resolve(a,false,false).is_empty())
	for bits in range(1,8):
		if bits&1: assert(Gear.add_paw(b,Gear.C.FRONT,100,true,true))
		if bits&2: assert(Gear.add_paw(b,Gear.C.HIND,100,true,true))
		var tail=Gear.add_tail(b,1) if bits&4 else &""
		b.binding_at(G).has_lock=true
		for pose in [a.Posture.SITTING,a.Posture.CROUCHING,a.Posture.SUPINE,a.Posture.STANDING]:
			if pose==a.Posture.STANDING and bits&2: continue
			a.posture=pose
			for prone in [false,true]:
				if prone and pose!=a.Posture.SUPINE: continue
				a.k9_prone=prone
				for rear in [false,true]:
					var state=Rules.resolve(a,rear,End.matches(b))
					for path in state.paths: found[path]=true
					if bits&3==3:
						assert(state.paths[0].ends_with("_locked.png") and state.paths[1].ends_with("_plus.png"))
		a.k9_prone=false
		a.posture=a.Posture.SITTING
		if bits&1: assert(b.remove_binding(F))
		if bits&2: assert(b.remove_binding(H))
		if tail: assert(b.remove_binding(tail))
	assert(Gear.add_paw(b,Gear.C.FRONT,100,true))
	assert(Gear.add_paw(b,Gear.C.HIND,80))
	assert(Rules.resolve(a,false,false).paths==["kneel_front_both_special.png","kneel_front_both.png"])
	var file=FileAccess.open("res://tools/k9/slots.csv.txt",FileAccess.READ)
	file.get_csv_line()
	var count=0
	while file.get_position()<file.get_length():
		var row=file.get_csv_line()
		assert(found.erase(row[0]),row[0])
		count+=1
	assert(found.is_empty() and count==148,str(found,count))
	print("K9 PORTRAIT LIST PASS ",count)
	# A separate scene prevents equipment changes from affecting flip selection.
	set_meta(T.PENDING,{"k9_mode":3})
	set_meta(T.DRAFT_SEED,701)
	change_scene_to_file("res://factory.tscn")
	await frames(6)
	var fresh=current_scene.get_node("Overlay/Location/CommandPanel")
	check_packaged(current_scene.player,fresh.portrait.get_node("K9Portrait"),fresh)
	await finish_suite()
