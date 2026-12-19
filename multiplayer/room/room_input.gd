extends Node
# Capture gameplay input while a chat editor owns focus. Restore precisely
# those listeners that were enabled, and only in their original scene.
# GUI input consumption alone does not reset Godot's polled movement state.
const DIRECTIONS = [&"move_west", &"move_east", &"move_north", &"move_south"]


static func clear_movement(game):
	for action in DIRECTIONS:
		if Input.is_action_pressed(action):
			game.chat_held[action] = true
			Input.action_release(action)


# OS auto-repeat can restore the action after Esc without a new press.
# Only guard keys held across a transition. Never suppress normal typing.
static func filter_repeat(game, event):
	if game.chat_held.is_empty() or not event is InputEventKey:
		return
	for action in DIRECTIONS:
		if not game.chat_held.has(action) or not event.is_action(action):
			continue
		if event.echo:
			Input.action_release(action)
		else:
			game.chat_held.erase(action)


static func pause_chat(game, owner):
	clear_movement(game)
	var stage = game.stage
	var p = stage.player
	game.holding = 0
	game.bolt_guard.cancel(p)
	p._release_controls()
	p.techniques.cancel_input()
	p.chat_active = true
	game.suspended.clear()
	var nodes = stage.find_children("*", "", true, false)
	nodes.append(stage)
	for node in nodes:
		if node != owner and node.is_processing_input():
			game.suspended.append(node)
			node.set_process_input(false)


static func resume_chat(game):
	clear_movement(game)
	var stage = game.stage
	if is_instance_valid(stage):
		for node in game.suspended:
			if (
				is_instance_valid(node)
				and not node.is_queued_for_deletion()
				and (node == stage or stage.is_ancestor_of(node))
			):
				node.set_process_input(true)
		stage.player.chat_active = false
		stage.player._release_controls()
	game.suspended.clear()


static func reserve(game, action, keys):
	if not InputMap.has_action(action):
		return
	for event in InputMap.action_get_events(action):
		if event is InputEventKey and (event.keycode in keys or event.physical_keycode in keys):
			if not game.filter_events.has(action):
				game.filter_events[action] = []
			game.filter_events[action].append(event)
			InputMap.action_erase_event(action, event)


static func restore(game):
	if game.dungeon_transfer:
		InputMap.action_erase_event("transfer_item", game.dungeon_transfer)
		game.dungeon_transfer = null
	for action in game.filter_events:
		for event in game.filter_events[action]:
			if not InputMap.action_has_event(action, event):
				InputMap.action_add_event(action, event)
	game.filter_events.clear()


var room
var block_left = false
var swallow_t = false


func _input(e):
	if not is_instance_valid(room) or not room.me or room.device.opened:
		return
	filter_repeat(room, e)
	if room.guard_input(e):
		get_viewport().set_input_as_handled()
		return
	if room.editing_name() or room.cards_open():
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if room.typing and room.chat_inside(e.position):
			return
		if e.pressed and room.typing:
			block_left = true
			room.close_chat()
		if block_left:
			get_viewport().set_input_as_handled()
			if not e.pressed:
				block_left = false
		return
	if not e is InputEventKey:
		return
	if e.keycode == KEY_T or e.physical_keycode == KEY_T:
		if e.pressed and not e.echo:
			swallow_t = false
			if not room.typing and not room.leaving.visible and not get_tree().paused and not room.orig.trying:
				room.open_chat()
				swallow_t = room.typing
		if swallow_t:
			get_viewport().set_input_as_handled()
			if not e.pressed:
				swallow_t = false
		return
	if room.typing and e.keycode == KEY_ESCAPE:
		if e.pressed and not e.echo:
			if room.chatbox.has_ime_text():
				room.chatbox.cancel_ime()
			else:
				room.close_chat()
		get_viewport().set_input_as_handled()
