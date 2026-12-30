extends "res://tools/verify_pickups.gd"
var stage
var box
var actor
var panel
var hud
func open_box(overlap:=false):
	seed(31415)
	stage=load(preload("res://factory/save_slots.gd").DEBUG_MAP).instantiate()
	actor=stage.get_node("Player")
	actor.build.points=Vector3i(4,3,5)
	root.add_child(stage)
	current_scene=stage
	await physics_frame
	panel=stage.contents_panel
	hud=stage.get_node("Overlay/Location")
	for entry in stage.containers:
		if entry.table:
			box=entry
			break
	var door=box.door
	actor.inventory.select(actor.Inventory.Slot.LEFT_HAND)
	actor.marker.global_rotation=0
	actor.global_position=door.interaction_point()+Vector2.DOWN*8
	actor.force_update_transform()
	var spring=stage.mana_springs.front()
	var initial:Vector2=spring.global_position
	if overlap:
		# This suite exercises release-to-cancel while restrained. Free taps have their own timed tests.
		actor.body.equip_binding(&"neck",actor.Body.Binding.Kind.COLLAR)
		spring.global_position=door.interaction_point()+Vector2(10,1)
		stage._item_area=Rect2()
		stage.perception.fixture_moved(spring,spring.survey_bounds())
	stage.camera.reset_smoothing()
	await physics_frame
	await refresh()
	stage.camera.reset_smoothing()
	box.loot.assign([stage.Loot.tool(1),stage.Loot.tool(4),stage.Loot.tool(3)])
	box.loot[0].uses_spent=2
	if overlap:check_overlap_grip(door,spring)
	check(not box.opened_once and stage.total==0,"box: closed container does not count")
	if not door.is_gripped():check(stage.try_interact(door,&"interact"),"grab door")
	for tick in 22:
		actor.perform_motion(door.axis())
		if door.opened:break
	door.release_grip()
	await physics_frame
	await refresh()
	check(panel.source==box and stage.interaction_target()==box, "box open and reachable")
	check(box.opened_once and stage.total==1 and box.loot.size()==3 and not box.searched,"box: first opening credits untouched stock")
	check(stage.counter._progress=="1 / %d"%stage.containers.size(),"box: HUD counts before pickup")
	if overlap:
		check_overlap_search(spring)
		spring.global_position=initial
		stage._item_area=Rect2()
		stage.perception.fixture_moved(spring,spring.survey_bounds())
		await refresh()

func world_button(point:Vector2,down:bool)->void:
	var click:=InputEventMouseButton.new()
	click.position=stage.get_canvas_transform()*point
	click.button_index=MOUSE_BUTTON_LEFT
	click.pressed=down
	root.push_input(click,true)

func click_world(point:Vector2)->void:
	world_button(point,true)
	world_button(point,false)

func check_overlap_grip(door,spring)->void:
	var handle:Vector2=door.interaction_point()
	var at:Vector2=stage.get_canvas_transform()*handle
	check(stage._spring_in_reach(spring) and spring.contains_pointer(handle),"spring covers handle")
	var face:=handle+Vector2(10,-2)
	check(spring.survey_bounds().has_point(face) and stage.perception.scene_at(face)==stage.perception.indices[box],"inspect box instead of overlapping spring")
	click_world(face)
	check(stage.perception.selected==stage.perception.indices[box] and not stage.channel,"clicking box body opens details")
	stage.perception.close_detail()
	check(stage.interaction_target()==door and hud.prompt_target==door,"handle wins over nearby spring")
	check(stage.interaction_target(handle,true)==door,"direct handle hit inside spring")
	var mana:float=actor.mana
	var reserve:float=actor.mana_stored
	actor.mana=actor.mana_limit
	actor.mana_stored=actor.mana_storage_capacity
	click_world(handle)
	check(door.is_gripped() and not stage.channel,"mouse grabs handle through spring")
	if door.is_gripped():door.release_grip()
	stage._cancel_hold()
	actor.mana=actor.mana_limit-5
	actor.mana_stored=reserve
	click_world(spring.global_position+Vector2.DOWN*10)
	check(stage.channel==spring,"start absorption beside closed box")
	finger(0,at,true)
	finger(0,at,false)
	check(door.is_gripped() and not stage.channel,"touch switches from absorbing to grabbing in one tap")
	actor.mana=mana
	stage._cancel_hold()

func check_overlap_search(spring)->void:
	var contact:Vector2=box.display_contact(box.interaction_point())
	# The open drawer moves the search point beyond a small spring's radius.
	spring.global_position=contact+Vector2(-8,3)
	stage.perception.fixture_moved(spring,spring.survey_bounds())
	check(spring.contains_pointer(contact) and stage.interaction_target(contact,true)==box,"search contact inside spring")
	press(KEY_E)
	check(stage.hold_target==box and stage._hold_item==box.loot.front() and not stage.channel,"E searches box through spring")
	press(KEY_E,false)
	stage._cancel_hold()
	var rim:Vector2=spring.global_position+Vector2.DOWN*10
	var mana:float=actor.mana
	actor.mana=actor.mana_limit-5
	check(stage.interaction_target(rim,true)==spring,"exposed spring remains selectable")
	click_world(rim)
	check(stage.channel==spring and stage.interaction_target()==spring,"absorption keeps the stop action")
	press(KEY_E)
	press(KEY_E,false)
	check(not stage.channel and stage.interaction_target()==box,"stopping absorption restores search")
	click_world(rim)
	check(stage.channel==spring,"absorb again before direct search")
	world_button(contact,true)
	check(stage.hold_target==box and not stage.channel,"press switches from absorbing to searching")
	world_button(contact,false)
	check(not stage.hold_target and box.loot.size()==3,"early release cancels without taking loot")
	actor.mana=mana

func wheel_up(control:Control)->void:
	var event:=InputEventMouseButton.new()
	event.position=root.get_final_transform()*control.get_global_rect().get_center()
	event.button_index=MOUSE_BUTTON_WHEEL_UP
	event.pressed=true
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func mixed_targets()->void:
	var a=place(stage,stage.Loot.tool(1))
	var b=place(stage,stage.Loot.tool(4))
	await refresh()
	var choices=stage.pickup_choices.duplicate()
	check(choices.size()==2 and hud.pickup_list.visible,"ground pile beside open container")
	if choices.size()==2:
		stage.select_pickup(choices.back())
		await refresh()
		wheel_up(hud.pickup_list)
		await refresh()
		check(stage.interaction_target()==choices.front(),"ground wheel stays on ground")
		for i in 2:
			press(KEY_Z)
			press(KEY_Z,false)
		await refresh()
		check(stage.interaction_target()==box and panel.selected==box.loot.front() and not hud.pickup_list.visible,"Z continues from ground to first box row")
		wheel_up(panel.buttons[box.loot.front()])
		await refresh()
		check(panel.selected==box.loot.back(),"box wheel wraps within container")
		tap(panel.shortcut)
		await refresh()
		check(stage.interaction_target()==choices.front(),"box: header follows keyboard into ground pile")
		wheel_up(panel.buttons[box.loot.front()])
		await refresh()
		press(KEY_Z)
		press(KEY_Z,false)
		await refresh()
		check(stage.interaction_target()==choices.front() and hud.pickup_list.visible,"Z wraps from box to ground")
		wheel_up(panel.buttons[box.loot.front()])
		await refresh()
		check(stage.interaction_target()==box and panel.selected==box.loot.back(),"wheel over inactive box takes focus")
		press(KEY_E)
		check(stage.hold_target==box and stage._hold_item==box.loot.back(),"E uses focused box beside ground pile")
		press(KEY_E,false)
		await refresh()
		press(KEY_Z)
		press(KEY_Z,false)
	a.queue_free()
	b.queue_free()
	await refresh()

func long_list()->void:
	var original=box.loot.duplicate()
	for i in 10:box.loot.append(stage.Loot.tool(i%5))
	box.restocked.emit()
	await refresh()
	var at:Vector2=panel.buttons[box.loot[2]].get_global_rect().get_center()
	check(panel.size.y<300 and panel.scroll.get_v_scroll_bar().visible,"long container stays compact")
	finger(0,at,true)
	drag(0,at-Vector2(0,18))
	drag(0,at-Vector2(0,12))
	finger(0,at-Vector2(0,12),false)
	await refresh()
	check(panel.scroll.scroll_vertical>0 and box.loot.size()==13,"short swipe ending inside row never takes")
	finger(0,at,true)
	drag(0,at+Vector2(24,0))
	drag(0,at)
	finger(0,at,false)
	await refresh()
	check(box.loot.size()==13,"returning after horizontal drag never takes")
	finger(0,at,true)
	finger(0,at,false,true)
	await refresh()
	check(box.loot.size()==13,"cancelled row touch never takes")
	wheel_up(panel.buttons[box.loot[2]])
	await refresh()
	var last=box.loot.back()
	check(panel.selected==last and panel.scroll.get_global_rect().encloses(panel.buttons[last].get_global_rect()),"wheel reveals last row")
	press(KEY_Z)
	press(KEY_Z,false)
	await refresh()
	check(panel.scroll.scroll_vertical==0 and panel.selected==original[0],"Z reveals first row after wrap")
	var hand=actor.Inventory.Slot.LEFT_HAND
	finger(0,at,true)
	for i in range(1,6):
		drag(0,at-Vector2(0,i*20))
		await process_frame
	finger(0,at-Vector2(0,100),false)
	await refresh()
	check(panel.scroll.scroll_vertical>=90 and actor.inventory.item_at(hand)==null,"swipe browses without taking")
	var visible=box.loot[4]
	tap(panel.buttons[visible])
	check(stage._hold_item==visible and box.loot.has(visible),"tap starts search after scroll")
	stage._advance_hold(2.0)
	await refresh()
	check(actor.inventory.remove_at(hand)==visible,"tap takes visible item after scrolling")
	var next=box.loot[2]
	press(KEY_Z)
	press(KEY_Z,false)
	press(KEY_E)
	stage._advance_hold(2.0)
	press(KEY_E,false)
	await refresh()
	check(actor.inventory.remove_at(hand)==original[1] and panel.selected==next,"taking a middle row retains position")
	wheel_up(panel.buttons[next])
	box.loot.assign(original)
	box.restocked.emit()
	await refresh()
	check(panel.scroll.scroll_vertical==0 and not panel.scroll.get_v_scroll_bar().visible,"short list clears scroll")

func mouse_search()->void:
	await open_box()
	var hand=actor.Inventory.Slot.LEFT_HAND
	var second=box.loot[1]
	check(panel.skip.visible and not box.contents_seen,"box: first reveal skippable but not seen")
	var origin:Vector2=actor.global_position
	await create_timer(.33).timeout
	var partial:=State.capture(stage)
	var slot:int=stage.containers.find(box)
	check(not partial.world.boxes[slot].contents_seen and partial.world.boxes[slot].seen_loot.size()==1,"box: save just the revealed row")
	actor.global_position+=Vector2(180,0)
	await physics_frame
	await refresh()
	check(not panel.visible,"box: stepping away dismisses contents")
	actor.global_position=origin
	await physics_frame
	await refresh()
	check(panel.source==box and panel.skip.visible and panel.buttons[second].has_node("Unveil"),"box: returning resumes unseen rows")
	check(not panel.buttons[box.loot[0]].has_node("Unveil"),"box: returning does not replay revealed row")
	tap(panel.skip)
	await refresh()
	check(not panel.skip.visible and not panel.buttons[second].has_node("Unveil") and not stage.hold_target,"box: skip reveals without taking")
	tap(panel.shortcut)
	await refresh()
	check(panel.selected==second and not stage.hold_target,"box: header cycles without pickup")
	var click:=InputEventMouseButton.new()
	click.position=root.get_final_transform()*panel.buttons[second].get_global_rect().get_center()
	click.button_index=MOUSE_BUTTON_LEFT
	for down in [true,false]:
		click.pressed=down
		Input.parse_input_event(click.duplicate())
		Input.flush_buffered_events()
	stage._advance_hold(0.35)
	await refresh()
	check(stage._hold_item==second and panel.progress>0 and box.loot.has(second) and not actor.inventory.item_at(hand),"mouse search shows progress after release")
	check(box.contents_seen,"box: opened contents marked seen")
	var index:int=stage.containers.find(box)
	var data:=State.capture(stage)
	actor.position+=Vector2(150,0)
	stage._advance_hold(2.0)
	check(not stage.hold_target and box.loot.has(second) and not actor.inventory.item_at(hand),"moving away cancels mouse search")
	check(State.Slots.load_run(self,bytes_to_var(var_to_bytes(data))),"load mid-search")
	await scene_changed
	await physics_frame
	var restored=current_scene.containers[index]
	check(restored.contents_seen,"box: observed contents survive the save")
	check(restored.opened_once and current_scene.total==1,"box: opening credit survives load")
	var item=restored.loot[1]
	check(current_scene._hold_item==item and current_scene._held_seconds>=0.35,"restore row and search progress")
	current_scene._advance_hold(2.0)
	check(current_scene.player.inventory.item_at(hand)==item and restored.loot.size()==2,"receive restored selection once")
	restored.door.opened=false
	restored.door.opened=true
	check(current_scene.total==1,"box: reopen does not duplicate credit")
	restored.door.opened=false
	var closed:=State.capture(current_scene)
	check(State.Slots.load_run(self,closed),"box: save after reclosing")
	await scene_changed
	await physics_frame
	check(current_scene.total==1 and current_scene.containers[index].opened_once and not current_scene.containers[index].door.opened,"box: closed partial container stays credited")
	check(State.Slots.load_run(self,bytes_to_var(var_to_bytes(partial))),"box: reload partial reveal")
	await scene_changed
	await physics_frame
	await refresh()
	restored=current_scene.containers[index]
	var reopened=current_scene.contents_panel
	check(not restored.contents_seen and not reopened.buttons[restored.loot[0]].has_node("Unveil") and reopened.buttons[restored.loot[1]].has_node("Unveil"),"box: restored rows retain individual reveal state")
	for row in data.world.boxes:
		row.erase("opened_once")
		row.erase("seen_loot")
	data.world.total=0
	check(State.Slots.load_run(self,bytes_to_var(var_to_bytes(data))),"box: load legacy open container")
	await scene_changed
	await physics_frame
	check(current_scene.total==1 and current_scene.containers[index].opened_once,"box: legacy open door reconstructs count")
	check(current_scene.containers[index].contents_seen,"box: legacy reveal flag remains valid")
	current_scene.reset_after_custody()
	check(current_scene.total==1 and current_scene.containers[index].opened_once,"box: restock preserves credit")
	unload_current_scene()
	await process_frame

func run()->void:
	await mouse_search()
	await open_box(true)
	var first=box.loot[0]
	var second=box.loot[1]
	var last=box.loot[2]
	var hand=actor.Inventory.Slot.LEFT_HAND
	var mouth=actor.Inventory.Slot.MOUTH
	var original=actor.inventory.remove_at(mouth)
	actor.inventory.select(mouth)
	var facing=actor.marker.global_rotation
	actor.marker.global_rotation=(box.interaction_point()-actor.global_position).angle()+PI/2
	check(actor.reaches_height(mouth,box.contact_height(),box.interaction_point()) and stage._listed_slot(box,first)==hand,"box: prefer hand even when the selected mouth can reach")
	actor.marker.global_rotation=facing
	if original:actor.inventory.receive(original,mouth,actor.held_height(mouth),actor.held_height(mouth))
	actor.inventory.select(hand)
	check(stage.interaction_target(box.door.handle_toward(actor.global_position),true)==box.door,"explicit handle click keeps priority")
	check(panel.selected==first and panel.shortcut.visible,"default search target")
	check(not hud.door_prompt.get_global_rect().intersects(panel.get_global_rect()),"search prompt clears list")
	check(not hud.door_prompt.get_global_rect().intersects(hud.info_panel.get_global_rect()),"search prompt clears fixture details")
	press(KEY_Z)
	press(KEY_Z,false)
	# A render frame may follow input before the next physics tick.
	hud._process(0.0)
	check(panel.selected==second and hud.door_prompt._icon==second.icon,"box and prompt switch on the same render")
	await refresh()
	check(panel.selected==second and hud.door_prompt._icon==second.icon,"prompt matches chosen tool")
	var bag=actor.inventory
	var file=stage.Loot.document(0)
	var spare=stage.Loot.document(1)
	var foot=actor.Inventory.Slot.FEET
	var filled=[]
	box.loot.append(spare)
	box.restocked.emit()
	for slot in actor.Inventory.Slot.size():
		if slot==foot:continue
		if not bag.has_room(slot):continue
		var held=file if slot==hand else stage.Loot.tool(1)
		if bag.receive(held,slot,actor.held_height(slot),actor.held_height(slot)):filled.append(slot)
	await refresh()
	check(bag.has_room(foot) and panel.selected==spare and stage._listed_slot(box,second)<0,"a free foot cannot reach a tabletop tool")
	check(panel.merge_labels[spare].text=="1 → 2" and not panel.shortcut.visible,"only reachable row previews stack size")
	check(panel.buttons[spare].accessibility_description=="数量 1 → 2","box: hand stack announces quantity without a mana cost")
	check(panel.buttons[second].self_modulate.a<1 and panel.buttons[spare].self_modulate.a==1,"unreachable tools dim independently")
	if bag.receive(stage.Loot.tool(2),foot,actor.held_height(foot),actor.held_height(foot)):filled.append(foot)
	await refresh()
	check(not bag.has_empty_slot() and panel.selected==spare and stage.interaction_target()==box,"full bag finds a stackable document after tools")
	var old_mana=actor.mana
	actor.mana=actor.POCKET_COST
	check(actor.move_pocket(hand,actor.Inventory.Slot.size()),"move stack to pocket")
	check(bag.receive(stage.Loot.tool(3),hand,actor.held_height(hand),actor.held_height(hand)),"refill hand")
	await refresh()
	check(panel.full_hint.visible and not panel.merge_labels[spare].visible and not panel.selected,"no pocket access when mana is low")
	check(hud.value_feedback.field_obstacle.encloses(panel.get_rect()),"mana feedback avoids open container")
	actor.mana=actor.POCKET_COST
	hud._process(0.0)
	check(panel.selected==spare and not panel.full_hint.visible,"pocket recovery refreshes the current row before physics")
	await refresh()
	check(panel.selected==spare and not panel.full_hint.visible and panel.merge_labels[spare].text=="−%d"%actor.POCKET_COST,"pocket cost replaces count when mana recovers")
	check(panel.buttons[spare].accessibility_description=="魔力 −%d"%actor.POCKET_COST,"box: pocket cost keeps its accessible unit")
	press(KEY_E)
	actor.mana=0
	hud._process(0.0)
	check(panel.buttons[spare].accessibility_description.is_empty(),"box: stale pocket cost cleared when mana is lost")
	stage._advance_hold(2.0)
	press(KEY_E,false)
	await refresh()
	check(box.loot.has(spare) and file.quantity==1 and not stage.hold_target,"losing pocket access cancels without taking")
	actor.mana=actor.POCKET_COST
	await refresh()
	var start:Vector2=panel.buttons[spare].get_node("ItemRow/Icon").get_global_rect().get_center()
	tap(panel.buttons[spare])
	check(stage._hold_item==spare and actor.mana==actor.POCKET_COST and file.quantity==1,"no merge or payment before search")
	stage._advance_hold(2.0)
	check(actor.mana==0 and file.quantity==2 and file.stack_members.has(spare) and not box.loot.has(spare),"pocket merge pays exactly once")
	actor.mana=old_mana
	check(hud.acquisition.pickups.back().start.is_equal_approx(start),"box: pickup flies from the displayed item")
	check(hud.acquisition.pickups.back().slot==hud.get_node("InventoryBar").buttons[actor.Inventory.Slot.size()],"pickup feedback targets the pocket")
	bag.pockets[0]=null
	for slot in filled:bag.remove_at(slot)
	await refresh()
	await mixed_targets()
	await long_list()
	press(KEY_Z)
	press(KEY_Z,false)
	await refresh()
	check(panel.selected==second,"cycle follows list order")
	wheel_up(panel.buttons[first])
	await refresh()
	check(panel.selected==first,"wheel over container")
	press(KEY_E)
	check(stage._hold_item==first and not stage.cycle_pickup(),"cannot switch mid-search")
	stage._advance_hold(.3)
	await refresh()
	check(panel.progress>0 and panel.progress<1,"progress on selected row")
	press(KEY_E,false)
	await refresh()
	check(panel.progress<0 and panel.selected==first and box.loot.size()==3,"release clears progress only")
	press(KEY_E)
	stage.finish_box_pickup(box,first,true)
	stage._advance_hold(2.0)
	press(KEY_E,false)
	await refresh()
	check(not stage.hold_target and actor.inventory.item_at(hand)==null and box.loot==[second,last],"removed target cancels without taking next item")
	wheel_up(hud.door_prompt)
	await refresh()
	check(panel.selected==last,"prompt wheel wraps")
	press(KEY_E)
	stage._advance_hold(2.0)
	press(KEY_E,false)
	await refresh()
	check(actor.inventory.item_at(hand)==last and box.loot==[second],"search takes selected item")
	var plate=hud.get_node("InventoryBar").buttons[hand].get_theme_stylebox("pressed")
	check(plate.grade==last.rarity,"active slot retains the item grade")
	check(not panel.shortcut.visible,"no shortcut for a single row")
	var bar=hud.get_node("InventoryBar")
	var layer=preload("res://factory/inventory_drag.gd").new(actor,hand,bar.panel_bounds,bar.buttons)
	hud.add_child(layer)
	var preview=layer.make_preview()
	check(not layer._on_ground(panel.get_global_rect().get_center()),"drag over container never discards")
	preview.free()
	layer.free()
	actor.inventory.remove_at(hand)
	await refresh()
	check(plate.grade==0,"empty slot clears grade")
	tap(panel.buttons[second])
	stage._advance_hold(2.0)
	await refresh()
	check(actor.inventory.item_at(hand)==second and box.searched and not panel.visible,"tap takes final item and closes list")
	check(stage.total==1,"box: emptying awards no second credit")
	await check_unveil()
	unload_current_scene()
	await create_timer(.5).timeout
	print("BOX ",checks," checks ",errors," errors")
	quit(int(errors>0))

func check_unveil()->void:
	var other=stage.containers.filter(func(b):return b!=box and b.kind!="safe" and not b.searched and not b.contents_seen).front()
	var rare=stage.Loot.tool(7)
	var common=stage.Loot.tool(0)
	var another=stage.Loot.tool(1)
	var blue=stage.Loot.tool(4)
	other.loot.assign([rare,common,blue,another])
	for entry in other.loot:stage.perception.sensed[entry]=true
	stage.perception.contents_changed(other)
	var info=stage.describe_fixture(other,false)
	var stacks:Array=info.back().items
	check(stacks.map(func(entry):return entry.rarity)==[1,1,2,3],"box: sensed items sorted by rarity")
	check(not other.contents_seen,"box: probing facts does not consume first reveal")
	stage.Fixture.order_by_grade(other.loot)
	check(other.loot==[common,another,blue,rare],"box: order keeps equal grades stable")
	var detail=hud.detail_window
	detail.show_facility(info,true,panel,other)
	var sensed=detail.fixture_marks.sensed
	check(not other.contents_seen and sensed.get_child(3).has_node("Unveil"),"box: first visible survey starts reveal")
	detail.close()
	panel.display(other,Rect2())
	check(panel.buttons[rare].has_node("Unveil"),"box: interrupted survey cannot skip later contents")
	panel.display(null,Rect2())
	await process_frame
	detail.show_facility(info,true,panel,other)
	await create_timer(6.0).timeout
	check(other.contents_seen,"box: completed survey reveals its items")
	check(stage.total==1 and not other.opened_once,"box: survey alone does not count")
	detail.close()
	panel.display(other,Rect2())
	check(not panel.buttons[rare].has_node("Unveil"),"box: sensed contents open immediately")
	panel.display(null,Rect2())
