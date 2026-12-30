extends "res://tools/k9/k9_suite.gd"

func _init():
	if OS.get_environment("K9_TEST_SAVE") != "isolated" or not OS.get_user_data_dir().contains("test-k9-gear"):
		quit(2)
		return
	run.call_deferred()


func frames(n):
	for i in n: await process_frame
const Actions=preload("res://mods/k9/actions.gd")
const Sizes=[Vector2i(1280,720),Vector2i(1440,900),Vector2i(1920,1080),Vector2i(1024,768),Vector2i(2560,1080)]


func layout(items):
	for size in Sizes:
		root.size=size
		await frames(5)
		var boxes=[]
		for item in items:
			assert(item.is_visible_in_tree())
			var box=item.get_global_transform_with_canvas()*Rect2(Vector2.ZERO,item.size)
			assert(root.get_visible_rect().encloses(box),str(size,box,item))
			for other in boxes:
				# Vanilla title and description line boxes share 4 px of font padding.
				var pad=4 if item is Label else 0
				assert(not other.intersects(box.grow(-pad)),str(size,item,other,box))
			boxes.append(box)
	root.size=Sizes[0]
	await frames(6)


func click(c):
	var point = c.get_global_transform_with_canvas() * (c.size/2)
	var move = InputEventMouseMotion.new()
	move.position = point
	root.push_input(move,true)
	for down in [true,false]:
		var e = InputEventMouseButton.new()
		e.position=point
		e.pressed=down
		e.button_index=1
		root.push_input(e,true)
		await frames(2)
	await frames(35)

func choose(prefix):
	for c in root.find_children("*","Button",true,false):
		if c.is_visible_in_tree() and c.text.contains(prefix):
			await click(c)
			return
	assert(false,prefix)

func press(code):
	for down in [true,false]:
		var event
		if code < JOY_BUTTON_MAX:
			event=InputEventJoypadButton.new()
			event.button_index=code
		else:
			event=InputEventKey.new()
			event.keycode=code
			event.physical_keycode=code
		event.pressed=down
		root.push_input(event,true)
		await frames(2)
	await frames(75)

func run():
	preload("res://factory/display_options.gd").k9_enabled = true
	root.size=Vector2i(1280,720)
	change_scene_to_file("res://factory/title_screen.tscn")
	await frames(100)
	print(root.size,root.get_visible_rect())
	await click(root.find_child("Start",true,false))
	await frames(20)
	current_scene.hub.depart()
	await frames(20)
	await choose("收押规格")
	var menu
	for node in root.find_children("*","",true,false):
		if node.get_script()==load("res://factory/terms_menu.gd"): menu=node
	var mode=menu.options["k9_mode"]
	await layout([mode.less,mode.more,mode.value,mode.title,mode.desc])
	for i in 3:
		await click(mode.more)
		assert(menu.selected["k9_mode"]==i+1)
	assert(menu.options["suit"].more.disabled and menu.options["sleeve"].more.disabled)
	await click(mode.less)
	assert(menu.selected["k9_mode"]==2)
	await click(mode.more)
	await layout([mode.less,mode.more,mode.value,mode.title,mode.desc])
	assert(mode.desc.get_line_count()==1 and mode.desc.get_minimum_size().x<=mode.desc.size.x)
	print("K9 TITLE PASS 5")
	await choose("开始游戏")
	await frames(100)
	assert(current_scene.scene_file_path=="res://pixel_top/factory_top.tscn")
	var a=current_scene.player
	var ui=a.get_node("K9Ending")
	var b=a.body
	assert(Actions.front(b) and Actions.hind(b))
	var panel
	for node in root.find_children("*","PanelContainer",true,false):
		if node.get_script()==load("res://factory/posture_controls.gd"): panel=node
	assert(panel and not panel.buttons[a.Posture.STANDING].visible)
	await layout([panel.k9_down,panel.buttons[a.Posture.SUPINE],panel.buttons[a.Posture.SITTING],panel.buttons[a.Posture.CROUCHING]])
	await press(KEY_F1)
	assert(a.posture!=a.Posture.STANDING)
	await press(KEY_F3)
	assert(a.posture==a.Posture.SUPINE and not a.k9_prone)
	await press(KEY_F3)
	assert(a.k9_prone)
	await press(JOY_BUTTON_DPAD_DOWN)
	assert(not a.k9_prone and a.posture==a.Posture.SUPINE)
	await press(JOY_BUTTON_DPAD_DOWN)
	assert(a.k9_prone)
	await press(KEY_F3)
	assert(not a.k9_prone)
	await click(panel.k9_down)
	assert(a.k9_prone)
	await frames(70)
	await click(panel.buttons[a.Posture.SUPINE])
	assert(not a.k9_prone)
	print("K9 POSTURE INPUT PASS")
	# Force just the special variant and locks, keeping the actual menu loadout.
	b.binding_at(&"mouth").dildo_gag=true
	for slot in [&"armbinder",&"thigh_root",&"mouth"]: assert(b.add_lock(slot))
	await frames(10)
	assert(ui.visible and paused and ui.resume.has_focus())
	await layout([ui.resume,ui.finish,ui.note])
	for key in [KEY_ESCAPE,JOY_BUTTON_B,JOY_BUTTON_A]:
		if key==JOY_BUTTON_B:
			await press(JOY_BUTTON_DPAD_RIGHT)
			assert(ui.finish.has_focus())
		await press(key)
		assert(not ui.visible and not paused and current_scene.player==a)
		assert(b.unlock(&"mouth") and b.add_lock(&"mouth"))
		await frames(8)
		assert(ui.visible and paused and ui.resume.has_focus())
	await press(JOY_BUTTON_DPAD_RIGHT)
	assert(ui.finish.has_focus())
	await press(JOY_BUTTON_A)
	assert(not paused and current_scene.scene_file_path=="res://factory/title_screen.tscn")
	print("K9 MODAL INPUT PASS")
	await finish_suite()
