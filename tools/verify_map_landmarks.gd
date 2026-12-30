extends SceneTree

const Marks := preload("res://factory/map_landmarks.gd")
const Slots := preload("res://factory/save_slots.gd")
const State := preload("res://factory/run_state.gd")
var failures := 0
var checks := 0
var changes := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("Map landmarks: " + label)

func touch(at: Vector2, pressed: bool, index := 0) -> void:
	var finger := InputEventScreenTouch.new()
	finger.index = index
	finger.position = root.get_final_transform() * at
	finger.pressed = pressed
	Input.parse_input_event(finger)
	Input.flush_buffered_events()

func tap(at: Vector2) -> void:
	touch(at, true)
	touch(at, false)

func map_key(code: Key) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		root.push_input(event,true)

func check_wheel(map) -> void:
	var center: Vector2 = map.size * .5
	var anchor := center + Vector2(144,-89)
	var point: Vector2 = map._geometry.transform.affine_inverse() * anchor
	var wheel := InputEventMouseButton.new()
	wheel.position = anchor
	for direction in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		wheel.button_index = direction
		for down in [true,false]:
			wheel.pressed = down
			root.push_input(wheel,true)
		check(map._zoom == (1 if direction == MOUSE_BUTTON_WHEEL_UP else 0), "map: wheel changes zoom by one step")
		var under_cursor: Vector2 = map._geometry.transform * point
		check(under_cursor.distance_to(anchor) < .01, "map: wheel preserves the plan point under the cursor")

func check_tracking(stage) -> void:
	var map = stage.overview
	var marks = stage.landmarks
	var mini = stage.minimap
	var edge: Vector2 = mini._bearing_point(Rect2(Vector2.ZERO, mini.size), Vector2(1,0.7).normalized())
	check(edge.x < mini.size.x - 28 or edge.y < mini.size.y - 26, "direction avoids expand button")
	edge = mini._bearing_point(Rect2(Vector2.ZERO,mini.size),Vector2(90,-56).normalized())
	check(edge.x < mini.size.x - 28 or edge.y > 26, "direction avoids resize grip")
	await process_frame
	await process_frame
	check(map._spots.size() >= 2, "known icons displayed")
	if map._spots.size() < 2: return
	var spots: Dictionary = map._spots.duplicate()
	var site = spots.keys()[0]
	var pos: Vector2 = spots[site]
	tap(pos)
	await process_frame
	check(map.visible and paused and marks.tracked == site, "touch selects without closing")
	check(map._target.visible and map._target_text == Marks.description(site), "selected landmark details")
	check(map._spots == spots, "selection preserves icon positions")
	tap(pos)
	check(not map._target.visible and marks.tracked == null and paused, "repeat tap clears selection")
	var second = spots.keys()[1]
	tap(spots[second])
	check(marks.tracked == second, "select another icon")
	tap(pos)
	check(marks.tracked == site, "switch destination directly")
	var fit: Transform2D = map._geometry.transform
	touch(pos,true)
	var drag := InputEventScreenDrag.new()
	var finish := pos + Vector2(24,18)
	drag.position = root.get_final_transform() * finish
	Input.parse_input_event(drag)
	Input.flush_buffered_events()
	touch(finish,false)
	check(marks.tracked == site and paused and map.visible, "drag from icon keeps destination")
	check(map._zoom == 0 and map._pan.is_equal_approx(finish-pos), "map: drag moves both axes at fit scale")
	check(map._zoom_buttons[0].disabled and not map._zoom_buttons[1].disabled, "map: panned fit allows reset but no further zoom out")
	check_wheel(map)
	check(map._pan.is_equal_approx(finish-pos), "map: wheel round trip keeps the dragged position")
	tap(map._zoom_buttons[1].get_global_rect().get_center())
	check(map._geometry.transform.is_equal_approx(fit) and map._zoom_buttons[1].disabled, "map: reset at fit scale restores centering")
	touch(pos,true)
	touch(finish,false)
	check(map.visible and map._pan.is_equal_approx(finish-pos) and marks.tracked == site,"map: release moves without a motion event")
	tap(map._zoom_buttons[1].get_global_rect().get_center())
	tap(map._target.get_global_rect().get_center())
	await process_frame
	check(map._zoom == 1 and map._spots.has(site), "focus selected landmark")
	tap(map._locate.get_global_rect().get_center())
	await process_frame
	var player: Vector2 = map._geometry.transform * map.player_point
	check(map._zoom == 1 and Rect2(Vector2.ZERO,map.size).grow(-map.BarHeight).has_point(player), "locate player keeps zoom")
	check(player.distance_to(map.size*.5) < .01, "map: locate centers both axes even when one fits")
	map._zoom_button(1)
	map._zoom_button(1)
	var direction: Vector2 = (map._centered+map._geometry.scale*marks.sites[site]-map.size*.5).sign()
	map._move_plan(direction*map._travel)
	await process_frame
	await process_frame
	check(map._edge_site == site, "map: destination outside view has an edge arrow")
	if map._edge_site:
		var arrow: Vector2 = map._spots[site]
		var tip: Vector2 = arrow + (arrow-map.size*.5).normalized()*23
		check(map._site_at(tip,13) == site, "map: mouse can click the arrow tip")
		tap(tip)
		await process_frame
		check(marks.tracked == site and not map._edge_site and map._spots.has(site), "map: edge arrow reveals destination without deselecting")
	var start: Vector2 = map.size*.5
	var axis := Vector2.RIGHT if map._travel.x > 0 else Vector2.DOWN
	map._move_plan(map._travel)
	touch(start,true)
	for amount in [90,85]:
		drag.position = root.get_final_transform() * (start+axis*amount)
		Input.parse_input_event(drag.duplicate())
		Input.flush_buffered_events()
	touch(start+axis*85,false)
	check(is_equal_approx((map._travel-map._pan).dot(axis),5.0), "map: pan reverses immediately after hitting limit")
	var previous_reveal: bool = map.reveal_all
	map.reveal_all = true
	map._frame()
	var player_side: Vector2 = (map._centered + map._geometry.scale * map.player_point - start).sign()
	map._move_plan(player_side * map._travel)
	await process_frame
	await process_frame
	check(map._player_edge.is_finite(), "map: offscreen player gets a bearing")
	if map._player_edge.is_finite():
		if map._edge_site:
			check(map._player_edge.distance_to(map._spots[site]) > 2*map.EdgeRadius, "map: separate player and destination touch areas")
		tap(map._player_edge)
		await process_frame
		await process_frame
		check(map.visible and map._player_edge == Vector2.INF and marks.tracked == site, "map: return without losing destination")
	map.reveal_all = previous_reveal
	map._frame()
	map._move_plan(Vector2.ZERO)
	map_key(KEY_RIGHT if axis == Vector2.RIGHT else KEY_DOWN)
	check(map._pan.dot(axis) < 0, "map: keyboard pans toward arrow")
	map_key(KEY_0)
	check(map._zoom == 0 and map._pan == Vector2.ZERO, "map: keyboard reset")
	var pinch_point: Vector2 = map._geometry.transform.affine_inverse() * start
	touch(start-Vector2(80,0),true)
	touch(start+Vector2(80,0),true,1)
	drag.index = 1
	for span in [150,145,75]:
		drag.position = root.get_final_transform() * (start+Vector2(span,0))
		Input.parse_input_event(drag.duplicate())
		Input.flush_buffered_events()
		check(map._zoom == (1 if span >= 145 else 0), "map: pinch zoom %d" % span)
		var midpoint := start + Vector2((span-80)*.5,0)
		var under_fingers: Vector2 = map._geometry.transform * pinch_point
		check(under_fingers.distance_to(midpoint) < .01, "map: pinch follows the moving midpoint")
	touch(start+Vector2(75,0),false,1)
	touch(start-Vector2(80,0),false)
	check(map.visible and paused and marks.tracked == site, "map: pinch release does not click")
	# Switching apps may drop the second finger's release.
	touch(start-Vector2(80,0),true)
	touch(start+Vector2(80,0),true,1)
	map.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	touch(start-Vector2(80,0),false)
	touch(start-Vector2(80,0),true)
	drag.index = 0
	drag.position = root.get_final_transform() * (start-Vector2(190,0))
	Input.parse_input_event(drag.duplicate())
	Input.flush_buffered_events()
	touch(start-Vector2(190,0),false)
	check(map.visible and map._zoom==0 and marks.tracked==site, "map: single drag after focus loss never zooms or clicks")
	touch(start+Vector2(80,0),false,1)
	var back := InputEventMouseButton.new()
	back.button_index = MOUSE_BUTTON_RIGHT
	back.pressed = true
	root.push_input(back,true)
	back.pressed = false
	root.push_input(back,true)
	await process_frame
	check(not paused and mini._spots.has(site), "minimap retains destination")
	stage.open_map()
	tap(map._clear.get_global_rect().get_center())
	check(not map._clear.visible and marks.tracked == null and paused, "clear without closing")

func run() -> void:
	seed(721)
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	await process_frame
	await process_frame
	var stage = current_scene
	var marks = stage.landmarks
	check(stage.minimap.landmarks == marks, "shared minimap discovery")
	var known := 0
	var hidden := 0
	for box in stage.containers:
		check(marks.sites.has(box) == stage.perception.known.has(box), "container discovery")
		if marks.sites.has(box): known += 1
		else: hidden += 1
	check(known > 0 and hidden > 0, "partial exploration")
	var box = stage.containers.filter(func(b): return not b.door.has_lock and not b.loot.is_empty() and not b.door.opened).front()
	var safe = stage.containers.filter(func(b): return b.door.has_lock and not b.searched).front()
	stage.perception.observe(box)
	stage.perception.observe(safe)
	marks.changed.connect(func(): changes += 1)
	stage.perception.observe(box)
	check(changes == 0 and Marks.kind(box) == Marks.Kind.CLOSED, "repeat discovery")
	check(Marks.kind(safe) == Marks.Kind.LOCKED, "locked safe")
	safe.door.unlock()
	check(changes == 1 and Marks.kind(safe) == Marks.Kind.CLOSED, "unlock redraw")
	box.door.opened = true
	check(changes == 2 and Marks.kind(box) == Marks.Kind.OPEN, "open redraw")
	box.door.opened = false
	check(changes == 3 and Marks.kind(box) == Marks.Kind.CLOSED, "close redraw")
	box.door.opened = true
	while not box.loot.is_empty():
		var before := changes
		stage.finish_box_pickup(box,box.loot.front(),true)
		check(changes > before, "item redraw")
		if not box.loot.is_empty(): check(Marks.kind(box) == Marks.Kind.OPEN, "partially searched")
	check(Marks.kind(box) == Marks.Kind.EMPTY, "empty box")
	var spring = stage.mana_springs.front()
	stage.perception.observe(spring)
	stage.player.mana = 0
	stage.player.mana_stored = 0
	spring.absorb(stage.player, 1.0)
	check(Marks.kind(spring) == Marks.Kind.MANA and Marks.description(spring).ends_with(str(ceili(spring.remaining))), "remaining mana")
	marks.toggle_tracking(spring)
	check(marks.tracked == spring, "track active spring")
	var before := changes
	spring.absorb(stage.player, 20.0)
	check(changes > before and Marks.kind(spring) == Marks.Kind.NONE, "depletion redraw")
	check(marks.tracked == null, "depletion clears destination")
	var hook = stage.player.hook_sources.back()
	before = changes
	marks.toggle_tracking(spring)
	marks.toggle_tracking(hook)
	check(marks.tracked == null and changes == before, "depleted and unknown destinations rejected")
	check(not marks.sites.has(hook), "hidden hook")
	stage.perception.observe(hook)
	check(marks.sites.has(hook) and Marks.kind(hook) == Marks.Kind.HOOK, "discover hook")
	for site in stage.ducts:
		stage.perception.observe(site)
		check(marks.sites.has(site) and Marks.kind(site) == Marks.Kind.VENT, "vent")
	for site in stage.crevices:
		stage.perception.observe(site)
		check(marks.sites.has(site) and Marks.kind(site) == Marks.Kind.CRACK, "crevice")
	var index: int = stage.containers.find(box)
	marks.toggle_tracking(hook)
	var snapshot := State.capture(stage)
	check(Slots.load_run(self,snapshot), "load map state")
	if failures == 0:
		await scene_changed
		await process_frame
		stage = current_scene
		marks = stage.landmarks
		hook = stage.player.hook_sources.back()
		box = stage.containers[index]
		spring = stage.mana_springs.front()
		check(marks.sites.has(hook), "remember remote hook")
		check(marks.tracked == null, "load clears temporary destination")
		check(marks.sites.has(box) and Marks.kind(box) == Marks.Kind.EMPTY, "remember empty box")
		check(Marks.kind(spring) == Marks.Kind.NONE, "remember depletion")
		check(not marks.sites.has(stage.mana_springs.back()), "keep unexplored sites hidden")
		stage.open_map()
		check(stage.overview.landmarks == marks, "shared overview discovery")
		await check_tracking(stage)
		var map = stage.overview
		var vent_button: Button = map._filters[Marks.Kind.VENT]
		check(map._counts[Marks.Kind.VENT]==stage.ducts.size(),"filter counts discovered vents")
		marks.toggle_tracking(hook)
		map._zoom_button(1)
		var prior: Vector2 = map._pan
		tap(vent_button.get_global_rect().get_center())
		await create_timer(.25,true).timeout
		await process_frame
		await process_frame
		check(map._kind==Marks.Kind.VENT and map._preview is Marks.Vent and marks.tracked==hook,"filter previews without replacing destination")
		check(map._spots.has(map._preview) and not map._spots.has(box),"filter hit targets match rendered symbols")
		var first = map._preview
		for vent in stage.ducts:
			check(map.player_point.distance_squared_to(marks.sites[first])<=map.player_point.distance_squared_to(marks.sites[vent]),"closest vent first")
		var strip: Rect2 = map._scrub.get_global_rect()
		check(map._mark_preview.visible and not map._mark_preview.get_rect().intersects(map._target.get_rect()),"map: preview and tracked controls are separate")
		var last_at := Vector2(strip.end.x-5,strip.get_center().y)
		tap(last_at)
		check(map._preview==map._matches.back() and marks.tracked==hook and paused,"map: seek keeps destination")
		touch(last_at,true)
		var scrub := InputEventScreenDrag.new()
		var begin := Vector2(strip.position.x+4,last_at.y)
		scrub.position = root.get_final_transform() * begin
		Input.parse_input_event(scrub)
		Input.flush_buffered_events()
		touch(begin,false)
		check(map._preview==first and marks.tracked==hook,"map: drag from last to first")
		tap(map._mark_preview.get_global_rect().get_center())
		check(marks.tracked==first and map._preview==first,"map: preview button tracks without losing filter")
		tap(map._mark_preview.get_global_rect().get_center())
		check(not marks.tracked and map._preview==first,"map: preview button clears")
		marks.toggle_tracking(hook)
		map_key(KEY_END)
		check(map._pan.is_equal_approx(map._focus_offset(marks.sites[hook])) and map._preview==first,"map: end locates target independently")
		var shoulder := InputEventJoypadButton.new()
		shoulder.pressed = true
		shoulder.button_index = JOY_BUTTON_LEFT_SHOULDER
		root.push_input(shoulder,true)
		check(map._preview==map._matches.back() and marks.tracked==hook,"map: shoulder cycles preview only")
		shoulder.pressed = false
		root.push_input(shoulder,true)
		map_key(KEY_PAGEDOWN)
		map_key(KEY_PAGEUP)
		check(map._preview==map._matches.back(),"cycle backward wraps")
		tap(map._browse_buttons[1].get_global_rect().get_center())
		check(map._preview==first and paused,"touch cycles forward without closing")
		map_key(KEY_RIGHT)
		var interrupted: Vector2 = map._pan
		await create_timer(.26,true).timeout
		check(map._pan==interrupted,"manual pan interrupts automatic travel")
		map_key(KEY_ENTER)
		check(marks.tracked==first,"keyboard marks preview")
		tap(map._reset_filter.get_global_rect().get_center())
		check(not map._scrub.visible and not map._mark_preview.visible and map._kind==-1 and not map._preview and marks.tracked==first,"reset filter keeps marker")
		check(map._zoom==1 and map._pan==prior,"clearing filter restores viewport")
		tap(vent_button.get_global_rect().get_center())
		map_key(KEY_BACKSPACE)
		check(not map._mark_preview.visible and map._pan==prior and map.visible and paused,"map: backspace restores viewport during motion")
		marks.toggle_tracking(first)
		tap(stage.overview._close.get_global_rect().get_center())
		check(not paused and not stage.overview.visible, "map: close button returns to play")
		marks.changed.connect(func(): changes += 1)
		before = changes
		stage.reset_after_custody()
		check(changes > before and Marks.kind(spring) == Marks.Kind.NONE, "restock redraw keeps depletion")
	unload_current_scene()
	await create_timer(0.5).timeout
	print("RESULT landmarks ", checks, " checks ", failures, " errors")
	quit(1 if failures else 0)
