extends Node

const Plates = preload("res://factory/floor_traps.gd")
const AlertRules = preload("res://factory/alert_rules.gd")
const Actor = preload("res://player/player.gd")
var room
var board
var actor
var run
var synced = false
var layout_count = 0
var pending = {}


func setup(source):
	room = source
	run = room.stage.coop_seed
	board = room.stage.traps
	actor = room.stage.player
	# Use the native rendering and flash timer. Only the host can spend a cell.
	board.set_physics_process(false)
	process_physics_priority = board.process_physics_priority
	if room.host:
		layout_count = board.plates.size()
		synced = true
	else:
		# Alert upgrades are generated once, against the host's layout and RNG.
		var refill = Callable(board, "_top_up")
		if board.encounter.alert_changed.is_connected(refill):
			board.encounter.alert_changed.disconnect(refill)
		board.plates.clear()
		board.spent.clear()
		board.revealed.clear()
		board.queue_redraw()
	if not get_parent():
		room.stage.add_child(self)


func _layout():
	return ["traps18", run, "map", board.plates.keys(), board.spent.keys()]


func joined(id):
	if room.host:
		room.send(id, _layout())


func tick(_now):
	if not room.host or board.plates.size() == layout_count:
		return
	layout_count = board.plates.size()
	var packet = _layout()
	for id in room.peers:
		room.send(id, packet)


func _physics_process(_delta):
	if not synced or room.loading or not room.dungeon or room.stage.coop_at_exit:
		return
	if actor.being_escorted or (actor.bed and actor.bed.transferring):
		return
	if actor.posture == Actor.Posture.STANDING and actor.step.active:
		return
	var at = actor.global_position
	var cell = Vector2i((at / Plates.GRID).round())
	if not board.plates.has(cell) or board.spent.has(cell):
		return
	if not _touching(cell, at):
		return
	if room.host:
		_claim(room.me, cell, actor.has_motors())
		return
	var now = Time.get_ticks_msec()
	if pending.get(cell, 0) > now:
		return
	pending[cell] = now + 1000
	# Keep the host's distance check valid after a teleport between samples.
	if not room.states.has(room.me) or room.position_of(room.me).distance_squared_to(at) > 40. * 40.:
		room.send(1, ["d14frame", room.expedition._snapshot()])
	room.send(1, ["traps18", run, "step", cell, actor.has_motors(), at])


func _touching(cell, at):
	var offset = (at - Vector2(cell) * Plates.GRID).abs()
	return maxf(offset.x, offset.y) <= Plates.HALF


func receive(id, msg):
	if msg.size() < 4 or msg[0] != "traps18" or not msg[1] is int or msg[1] != run:
		return
	if room.host:
		if not room.peers.has(id) or msg[2] != "step" or msg.size() != 6:
			return
		if not msg[3] is Vector2i or not msg[4] is bool or not msg[5] is Vector2 or not msg[5].is_finite():
			return
		if not room.states.has(id) or room.states[id][8] or not board.plates.has(msg[3]):
			return
		if not _touching(msg[3], msg[5]):
			return
		# The previous movement sample may precede this physics frame by 90 ms.
		if room.position_of(id).distance_squared_to(msg[5]) > 48. * 48.:
			return
		_claim(id, msg[3], msg[4])
		return
	if id != 1:
		return
	if msg[2] == "map" and msg.size() == 5:
		_merge(msg[3], msg[4])
	elif (
		msg[2] == "spent"
		and msg.size() == 7
		and msg[3] is Vector2i
		and msg[4] is int
		and msg[5] is int
		and msg[6] is int
		and msg[6] in range(101)
	):
		var cell = msg[3]
		if not board.plates.has(cell) or board.spent.has(cell) or msg[5] not in range(Plates.NAMES.size()):
			return
		var local_hit = msg[4] == room.me and pending.has(cell)
		_spend(cell)
		if local_hit and not room.stage.coop_at_exit:
			_effect(cell, msg[5], msg[6])


func _merge(cells, used):
	if not cells is Array or not used is Array or cells.size() > Plates.COUNT.back() or used.size() > cells.size():
		return
	for cell in cells:
		if not cell is Vector2i:
			return
	for cell in used:
		if not cell is Vector2i or cell not in cells:
			return
	# The set of used cells can only grow during one run. A snapshot never
	# replays an effect, even if a reconnecting player gets the same seat.
	for cell in cells:
		board.plates[cell] = Plates.UNROLLED
	for cell in used:
		board.spent[cell] = true
		board.revealed.erase(cell)
		pending.erase(cell)
	synced = true
	board.queue_redraw()


func _spend(cell):
	board.spent[cell] = true
	board.revealed.erase(cell)
	pending.erase(cell)
	board.queue_redraw()


func _claim(id, cell, motors):
	if board.spent.has(cell):
		if id != room.me:
			room.send(id, ["traps18", run, "spent", cell, 0, 0, 0])
		return
	_spend(cell)
	# A contact must not alter the stream used to place later alert upgrades.
	var kind = board.contact_rng.randi_range(0, Plates.Kind.VIBRATION if motors else Plates.Kind.HEAD)
	var alert = board.encounter.alert
	var packet = ["traps18", run, "spent", cell, id, kind, alert.value]
	for peer in room.peers:
		room.send(peer, packet)
	if id == room.me:
		_effect(cell, kind, alert.value)
	# The alarm changes the shared alert and dispatches a drone, once.
	if kind == Plates.Kind.ALARM:
		board.encounter.trigger_alarm(Vector2(cell) * Plates.GRID, alert.trap.alarm)


func _effect(cell, kind, level):
	# The winner may have walked off the plate while waiting for confirmation.
	# Use the original contact cell and native effects without moving the actor.
	board._flash.position = Vector2(cell) * Plates.GRID
	board._flash_kind = kind
	board._flash.show()
	board._flash.queue_redraw()
	board._pulse = .52
	board.set_process(true)
	actor.action_reported.emit("触发了" + Plates.NAMES[kind], &"machine")
	var encounter = board.encounter
	# Use the host's tier at the instant of the contact, even across an alert change.
	var rules = AlertRules.new()
	rules.value = level
	match kind:
		Plates.Kind.MARK:
			actor.pleasure.apply_mark(rules.trap.mark)
		Plates.Kind.HEAD:
			rules.head_trap(actor.body)
		Plates.Kind.HEELS:
			rules.fit_trap_gear(actor.body, &"footwear")
		Plates.Kind.STIMULUS:
			rules.stimulus_trap(actor.body, encounter.rng)
		Plates.Kind.VIBRATION:
			actor.start_overdrive(rules.trap.overdrive)
		Plates.Kind.BIND:
			rules.bind_trap(actor.body, encounter.rng)
