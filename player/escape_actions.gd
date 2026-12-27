extends RefCounted

const Terms := preload("res://factory/terms.gd")
const Effects := preload("res://modpanel/actor_effects.gd")

const Body := preload("res://player/body_parts.gd")
const Binding := Body.Binding
const Balance := preload("res://player/balance_struggle.gd")
const Slip := Body.Slip
signal manual_effort
signal qte_started
signal qte_stamina_spent(amount: float)
signal forced_release(side: int)
signal qte_interrupted
const Inventory := preload("res://player/inventory.gd")
const Item := Inventory.Item
const WALL_SOURCE := Inventory.Slot.FEET + 1
const MAGIC_SOURCE := WALL_SOURCE + 1
const BLADE_SOURCE := MAGIC_SOURCE + 1
const TOOL_SOURCES := [Inventory.Slot.LEFT_HAND, Inventory.Slot.RIGHT_HAND, Inventory.Slot.FEET, WALL_SOURCE, BLADE_SOURCE, Inventory.Slot.MOUTH]
const CarriedAccess := preload("res://modpanel/access.gd")
var telekinesis
const TOOL_METHODS := [Binding.Method.CUT, Binding.Method.OIL, Binding.Method.KEY, Binding.Method.PICK]
enum Action { UNAVAILABLE, CHANNEL, TIMER, BALANCE, SLIP, TOOL }
const FINISH_SECONDS := 2.0
const FINISH_DRAIN := 3.0
const TOOL_SECONDS := [2.0, 2.8, 3.6, 4.4]

var actor: CharacterBody2D
var body: Body
var find_installation: Callable
var installation: Node2D:
	get: return find_installation.call() if find_installation.is_valid() else null
var target: Binding
var balance: Balance
var slip_round: Slip
var paying_qte_stamina := false
var slot: StringName
var method: Binding.Method
var suit_hand_site := &""
var _tool: Item
var _tool_source := -1
var _channel_oiled := false
var _channel_started := false
const PickTrial := preload("res://factory/lockpick_trial.gd")
var picking := false
var _muscle_used := false
var progress := 0.0
var elapsed: float:
	get: return progress * duration
var _base_duration := 0.0
var bead_steps := 0
var duration: float:
	get:
		var seconds: float = TOOL_SECONDS[body.impairment_at(slot)] if _tool else _base_duration
		if target and method == Binding.Method.UNTIE: seconds *= target.untie_time_factor()
		return seconds * actor.attribute_time_factor(actor.personal_strength_at(slot)) * (actor.tool_time_factor(_tool) if _tool else 1.0)

func _init(player: CharacterBody2D, parts: Body) -> void:
	actor = player
	body = parts
	body.equipment_changed.connect(_refresh_balance_region)

func _refresh_balance_region() -> void:
	if not target: return
	var chest := slot in Binding.CHEST_SLOTS
	if chest and not balance and not slip_round:
		# Inserting or removing rings moves the same belt or rope between layers.
		var point := body.chest_belt_slot()
		if body.binding_at(point) == target: slot = point
	# A released QTE target belongs to the scoring callback until it publishes the result.
	var settling := (balance != null or slip_round != null) and target.released_by(method)
	var displaced := (chest or target.is_tape) and (body.binding_at(slot) != target or body.covered_by_suit(slot))
	if body.covered_by_tape(slot) or (displaced and not settling):
		cancel()
		return
	if balance:
		balance.other_region_levels = body.other_restraint_levels(slot)

func bead_margin() -> int:
	var item := body.binding_at(Binding.BEADS)
	if item and bead_steps > 0 and method == Binding.Method.UNTIE:
		return actor.personal_strength_at(Binding.BEADS, true) + actor.environment_at(Binding.BEADS).x - item.bead_strength()
	return actor.struggle_strength_at(Binding.BEADS) - item.bead_strength() if item else -1

func can_untie(point: StringName) -> bool:
	var item := reachable_fastening(point)
	return item != null and item.allows(Binding.Method.UNTIE)

func reachable_fastening(point: StringName) -> Binding:
	var item := body.binding_at(point)
	if item and item.kind == Binding.Kind.K9_TAIL and body.hand_capacity == 0: return null
	if body.miracle_rank or body.arm_grade > 1 or not item or not item.has_hand_fastening or not hand_reaches(point):
		return null
	return item

func foot_in_reach(point: StringName) -> bool:
	if body.upper_back_method in [Body.Upper.Back.JAPANESE, Body.Upper.Back.PRAYER]:
		return false
	if actor.posture == actor.Posture.SITTING:
		return true
	# Talent gates use allocated points, never the bonus from reaching the target.
	return actor.posture == actor.Posture.SUPINE and actor.build.points.y >= (10 if point == &"ankle" else 5)

func hand_reaches(point: StringName) -> bool:
	if Body.K9.no_hands(body): return false
	if point == body.Binding.WAND or not body.is_worn(point) or body.egg_blocked(point) or body.covered_for_tools(point):
		return false
	if body.arm_grade <= 1:
		return true
	if body.hand_point(point):
		return true
	# Physical reach doesn't require a free item slot. Tool use checks the slot separately.
	if point in Body.FOOT_POINTS:
		return foot_in_reach(point)
	if body.arm_grade > 2 or actor.posture == actor.Posture.SUPINE:
		return false
	return point == &"thigh_root" or (point == &"footwear" and actor.posture == actor.Posture.SITTING)

func toes_reach(point: StringName) -> bool:
	return (body.toe_rank > 0 and body.hand_point(point) and body.is_worn(point)
		and not body.covered_for_tools(point) and actor.inventory.can_use_slot(Inventory.Slot.FEET, true)
		and not body.covered_by_suit(&"toes") and foot_in_reach(&"toes"))

func toe_assists(point: StringName) -> bool:
	return body.toe_rank >= 2 and toes_reach(point)

func hand_assists(point: StringName) -> bool:
	# Contact can still permit a tool in a shared slot, but leverage needs both sites free.
	return (body.arm_grade > 1 and body.palm_finger_count == 0 and hand_reaches(point)) or toe_assists(point)

func has_reach_hint(point: StringName) -> bool:
	return hand_reaches(point) or toes_reach(point)

func tool_at(point: StringName, source: int) -> Item:
	if actor.locked or target or actor.recovery_stage() < actor.Recovery.ACTION:
		return null
	var binding := body.binding_at(Binding.SUIT_FRONT if body.suit_hand(point) else point)
	return _reachable_tool(point, source, binding) if binding else null

func _reachable_tool(point: StringName, source: int, binding: Binding) -> Item:
	if CarriedAccess.enabled_for("carried"):
		if source == MAGIC_SOURCE:
			return _tool if _tool and telekinesis.available(_tool, point) else null
		if source >= 0 and source < Inventory.Slot.size() and source != actor.inventory.handle_slot:
			var held: Item = actor.inventory.item_at(source)
			return held if held and held.can_use_on(binding, point) else null
	if body.covered_for_tools(point) and not body.suit_hand(point):
		return null
	if source == BLADE_SOURCE:
		return actor.magic_knife if actor.direct_blade() and actor.magic_knife.can_use_on(binding,point) else null
	if source == MAGIC_SOURCE:
		return _tool if _tool and telekinesis.available(_tool, point) else null
	if source == WALL_SOURCE:
		var site := installation
		var installed: Item = site.tool_at(actor, point) if site else null
		return installed if installed and installed.can_use_on(binding, point) else null
	var feet := source == Inventory.Slot.FEET
	if not feet and not Inventory.is_hand(source): return null
	if not actor.inventory.slot_enabled(source) or (feet and actor.inventory.handle_slot == source):
		return null
	var tool: Item = actor.inventory.item_at(source)
	if not tool or not tool.can_use_on(binding, point):
		return null
	return tool if (toes_reach(point) if feet else hand_reaches(point)) else null

func tool_sources(point: StringName) -> Dictionary[int, Item]:
	var sources: Dictionary[int, Item] = {}
	for source: int in TOOL_SOURCES:
		var tool := tool_at(point, source)
		if tool:
			sources[source] = tool
	return sources

func _action_dexterity(point: StringName, way: Binding.Method) -> int:
	return actor.slip_dexterity_at(point) if way == Binding.Method.SLIP else actor.escape_dexterity_at(point)

# Linked wear still uses the neighboring piece's own unassisted slip gate.
func _resolution_dexterity(point: StringName) -> int:
	return _action_dexterity(point, method) if point == slot else actor.escape_dexterity_at(point)

func _body_action(point: StringName, item: Binding, way: Binding.Method, allow_current := false) -> Action:
	var busy := target != null and not (allow_current and target == item and point == slot)
	if actor.locked or busy or not item:
		return Action.UNAVAILABLE
	# Only gate the start. A funded attempt can spend its remaining stamina.
	if not allow_current and actor.recovery_stage() < actor.Recovery.ACTION:
		return Action.UNAVAILABLE
	if point == Binding.BEADS and way == Binding.Method.STRUGGLE and bead_margin()<0:
		return Action.UNAVAILABLE
	if point == Binding.BEADS and way == Binding.Method.STRUGGLE:
		return Action.TIMER if body.beads_accessible() else Action.UNAVAILABLE
	if way == Binding.Method.UNTIE:
		return Action.TIMER if can_untie(point) else Action.UNAVAILABLE
	if way == Binding.Method.STRUGGLE and item.struggle_damage_limit(actor.struggle_strength_at(point)) <= 0.0:
		return Action.UNAVAILABLE
	if way not in [Binding.Method.STRUGGLE, Binding.Method.SLIP] or not body.allows_active(item, way, _action_dexterity(point, way)):
		return Action.UNAVAILABLE
	if item.state(way) >= Binding.State.LOOSE:
		return Action.CHANNEL
	return Action.BALANCE if way == Binding.Method.STRUGGLE else Action.SLIP

func _tool_for(point: StringName, source: int, way: Binding.Method) -> Item:
	var tool := tool_at(point, source)
	return tool if tool and tool.use_method == way else null

func can_choose_qte_method(point: StringName, way: Binding.Method) -> bool:
	if actor.recovery_stage() < actor.Recovery.ACTION: return false
	return _body_action(point, body.binding_at(point), way, balance != null or slip_round != null) != Action.UNAVAILABLE

func can_start(point: StringName, way: Binding.Method, source := -1) -> bool:
	if way in TOOL_METHODS:
		return _tool_for(point, source, way) != null
	return _body_action(point, body.binding_at(point), way) != Action.UNAVAILABLE

func start_remote(point: StringName, tool: Item) -> bool:
	if target or actor.locked or not telekinesis.available(tool, point):
		return false
	_tool = tool
	if start(point, tool.use_method, MAGIC_SOURCE):
		return true
	_tool = null
	return false

func start(point: StringName, way: Binding.Method, source := -1) -> bool:
	var item := body.binding_at(point)
	var action: Action
	if way in TOOL_METHODS:
		var tool := _tool_for(point, source, way)
		if not tool:
			return false
		if body.suit_hand(point):
			suit_hand_site = point
			point = Binding.SUIT_FRONT
			item = body.binding_at(point)
		_tool = tool
		_tool_source = source
		action = Action.TOOL
	else:
		action = _body_action(point, item, way)
		if action == Action.UNAVAILABLE:
			return false
	var pulling := point == Binding.BEADS and way == Binding.Method.UNTIE
	if (way == Binding.Method.STRUGGLE or pulling) and actor.muscle_uses > 0:
		actor.muscle_active = true
		_muscle_used = false
	if point == Binding.BEADS and way == Binding.Method.STRUGGLE:
		actor.voluntary_action.emit()
		var force: int = actor.struggle_strength_at(point)
		_use_muscle()
		actor.muscle_active = false
		return body.pull_beads(force,true)
	if way == Binding.Method.UNTIE and not toe_assists(point): actor.bells.release()
	actor.voluntary_action.emit()
	slot = point
	method = way
	target = item
	if action not in [Action.BALANCE, Action.SLIP]:
		manual_effort.emit()
	match action:
		Action.BALANCE:
			bind_balance(Balance.new(item, actor.struggle_strength_at(point), randi(), item.action_dexterity(actor.escape_dexterity_at(point))))
			_refresh_balance_region()
			balance.hold_factor = actor.attribute_time_factor(actor.escape_strength_at(slot))
			qte_started.emit()
		Action.SLIP:
			bind_slip(Slip.new(item, item.action_dexterity(actor.slip_dexterity_at(point))))
			slip_round.hold_factor = actor.attribute_time_factor(slip_round.dexterity)
			qte_started.emit()
		Action.CHANNEL:
			_channel_oiled = way == Binding.Method.SLIP and item.oiled_slips > 0
			progress = 1.0 - item.remaining_ratio(way) / Binding.LOOSE_RATIO
		Action.TIMER:
			if point == Binding.BEADS:
				bead_steps = item.bead_count()
			else:
				_base_duration = FINISH_SECONDS * maxi(1, body.occupied_neighbors(point, way).size())
	return true

func bind_balance(game: Balance) -> void:
	balance = game
	balance.zone_scored.connect(_resolve_struggle_zone)

func bind_slip(game: Slip) -> void:
	slip_round = game
	slip_round.stroke_resolved.connect(_resolve_slip)

func _use_muscle() -> void:
	if actor.muscle_active and not _muscle_used:
		actor.muscle_uses -= 1
		_muscle_used = true

func cancel() -> void:
	picking = false
	actor.muscle_active = false
	if slip_round:
		slip_round.stroke_resolved.disconnect(_resolve_slip)
		slip_round = null
	if balance:
		balance.zone_scored.disconnect(_resolve_struggle_zone)
		balance = null
	_tool = null
	suit_hand_site = &""
	_tool_source = -1
	_channel_oiled = false
	_channel_started = false
	target = null
	slot = &""
	progress = 0.0
	_base_duration = 0.0
	bead_steps = 0
	bead_effort = 0.
	bead_chain = 0
	bead_elapsed = 0.

const BEAD_THRESHOLD := 5
var bead_effort := 0.
var bead_chain := 0
var bead_elapsed := 0.

func bead_risk() -> bool:
	return bead_steps>0 and target.bead_count()>1 and bead_margin()>=BEAD_THRESHOLD

func bead_interval() -> float:
	return maxf(.078,.148-.014*(bead_chain-1))

func drag_bead(delta: float, tension: float) -> bool:
	if not bead_steps or not target or actor.locked or body.binding_at(slot)!=target or not can_untie(slot):
		return false
	var margin := bead_margin()
	if delta<=0. or bead_chain>0: return false
	if margin<0:
		var limit := .84/(1.+.13*(-margin-1))
		bead_effort = lerpf(minf(bead_effort,limit),limit*clampf(tension,0.,1.),1.-exp(-delta*(6. if tension>0. else 14.)))
		if bead_effort<.001: bead_effort=0.
		return false
	var seconds := .19 + .71/(1.+margin*.55)
	bead_effort = clampf(bead_effort + delta*clampf(tension,-1.,1.)/seconds,0.,1.)
	if bead_effort<1.: return false
	bead_effort = 0.
	# Latch before removal changes the remaining count.
	if bead_risk(): bead_chain = 1
	return _pull_one_bead()

func _pull_one_bead() -> bool:
	# Spend on the first successful pull, before feedback can cancel the action.
	_use_muscle()
	var left := target.bead_count()-1
	if left==0:
		cancel()
		var removed := body.take_off(Binding.BEADS)
		actor.action_resolved.emit(removed)
		return removed
	progress = 1.-float(left)/bead_steps
	return body.pull_beads(target.durability-left*10.)

func effort_factor() -> float:
	var factor := 1.0 + Terms.factor("effort")
	if actor.bed and actor.bed.on_surface:
		factor *= actor.bed.ESCAPE_COST
	return factor

func advance(delta: float) -> void:
	if not target or delta <= 0.0:
		return
	var free_tool := _tool != null and CarriedAccess.enabled_for("carried") and (
		(_tool_source >= 0 and _tool_source < Inventory.Slot.size()) or _tool_source == MAGIC_SOURCE)
	if actor.locked or (body.covered_by_suit(slot) and not free_tool) or body.binding_at(slot) != target or (not free_tool and (target.gear or balance) and not body.allows_active(target, method, _action_dexterity(slot, method))):
		cancel()
		return
	if (target.gear and not free_tool) or balance:
		var dexterity: int = actor.escape_dexterity_at(slot) if method in [Binding.Method.STRUGGLE, Binding.Method.SLIP] else actor.dexterity_at(slot)
		if not body.allows_active(target, method, dexterity):
			cancel()
			return
	if method==Binding.Method.STRUGGLE and actor.spell_cooldowns.has("terms_fatigue"): delta *= 1.0-Terms.factor("arms")
	if slip_round:
		var assisted_dex: int = actor.slip_dexterity_at(slot)
		if not body.allows_active(target, Binding.Method.SLIP, assisted_dex):
			cancel()
			return
		var dex := target.action_dexterity(assisted_dex)
		if slip_round.dexterity != dex:
			slip_round.set_dexterity(dex)
		if slip_round.finished():
			cancel()
			return
		slip_round.refresh_stage()
		slip_round.hold_factor = actor.attribute_time_factor(slip_round.dexterity)
		if slip_round.needs_frame():
			var factor := effort_factor()
			_pay_qte(slip_round.advance(delta, actor.stamina_budget() / factor), factor)
		return
	if balance:
		var force: int = actor.struggle_strength_at(slot)
		if target.struggle_damage_limit(force) <= 0.0:
			finish_balance()
			return
		var dex := target.action_dexterity(actor.escape_dexterity_at(slot))
		if balance.strength != force or balance.dexterity != dex:
			balance.set_attributes(force, dex)
		balance.hold_factor = actor.attribute_time_factor(actor.escape_strength_at(slot))
		if balance.held[0] or balance.held[1]:
			_use_muscle()
		var factor := effort_factor()
		_pay_qte(balance.advance(delta, actor.stamina_budget() / factor), factor)
		if not balance:
			return
		if actor.stamina_empty():
			balance.phase = Balance.Phase.FINISHED
		if balance.phase == Balance.Phase.FINISHED:
			finish_balance()
		return
	if _tool:
		if _reachable_tool(suit_hand_site if suit_hand_site else slot, _tool_source, target) != _tool or _tool.use_method != method:
			cancel()
		elif method==Binding.Method.PICK:
			if not picking:
				begin_pick()
		elif _advance_bar(delta, duration):
			_finish_tool()
		return
	if method == Binding.Method.UNTIE:
		if not can_untie(slot):
			cancel()
		elif bead_steps>0:
			if bead_chain>0:
				bead_elapsed += delta
				while bead_chain>0 and bead_elapsed>=bead_interval():
					bead_elapsed -= bead_interval()
					bead_chain += 1
					if not _pull_one_bead():
						cancel()
						break
			return
		elif _advance_bar(delta, duration):
			var point := slot
			cancel()
			var worn := body.binding_at(point)
			var removed := body.take_off(point)
			if removed and worn.kind in Binding.RINGS:
				actor.pleasure.gain(body.vibration_gain(Binding.RING_RELEASE_GAIN[worn.kind]))
			actor.action_resolved.emit(removed)
		return
	if _body_action(slot, target, method, true) != Action.CHANNEL:
		cancel()
		return
	var item := target
	var point := slot
	var time_factor: float = actor.attribute_time_factor(target.action_dexterity(actor.slip_dexterity_at(point))) if method == Binding.Method.SLIP else actor.attribute_time_factor(actor.escape_strength_at(slot))
	var drain := FINISH_DRAIN * effort_factor()
	var funded := minf(delta, actor.stamina_budget() / drain)
	if funded > 0.0:
		_use_muscle()
	var used := body.advance_loose_escape(point, method, actor.struggle_strength_at, _resolution_dexterity,
			funded / time_factor, _channel_oiled, not _channel_started)
	_channel_started = target == item and used > 0.0
	actor.spend_stamina(used * time_factor * drain)
	if body.binding_at(point) != item:
		if target == item:
			cancel()
		actor.action_resolved.emit(true)
	elif target == item:
		if actor.stamina_empty() or _body_action(point, item, method, true) != Action.CHANNEL:
			cancel()
		else:
			progress = 1.0 - item.remaining_ratio(method) / Binding.LOOSE_RATIO

func _advance_bar(delta: float, seconds: float) -> bool:
	progress = minf(1.0, progress + delta / seconds)
	return is_equal_approx(progress, 1.0)

func begin_pick(saved := {}) -> void:
	picking = true
	PickTrial.begin(actor, target, actor.tool_time_factor(_tool), _pick_result.bind(target, _tool), slot, saved)

func _pick_result(result:int, original:Binding, tool:Item)->void:
	if not picking or target!=original or _tool!=tool:return
	if body.binding_at(slot)!=original or _reachable_tool(slot,_tool_source,original)!=tool:
		cancel()
	elif result==PickTrial.Result.OPEN:
		_finish_tool()
	else:
		var source:=_tool_source
		cancel()
		if result==PickTrial.Result.BROKEN:
			_spend_tool(source, tool)
			actor.report_action("开锁失败", &"blocked", tool)
		else:
			actor.report_action("取消开锁", &"info", tool)
		actor.action_resolved.emit(false)

func _spend_tool(source: int, tool: Item) -> void:
	if source == BLADE_SOURCE:
		tool.use_once()
	elif source == MAGIC_SOURCE:
		telekinesis.spend(tool)
	elif source == WALL_SOURCE:
		tool.use_once()
		installation.tool_used()
	else:
		actor.inventory.use_held(source, source == Inventory.Slot.FEET)

func _finish_tool() -> void:
	var tool := _tool
	var source := _tool_source
	var point := suit_hand_site if suit_hand_site else slot
	var way := method
	var scale := 0.5 if Inventory.is_hand(source) and actor.inventory.hand_capacity == 1 else 1.0
	var fraction := tool.effect_fraction * scale
	var puncturing := body.needs_puncture(suit_hand_site)
	cancel()
	_spend_tool(source, tool)
	if puncturing:
		actor.action_resolved.emit(body.pierce_suit(point))
		return
	if way in [Binding.Method.KEY, Binding.Method.PICK]:
		if body.unlock(point): actor.manual_unlock.emit()
	else:
		body.apply_tool(point, way, fraction)
	actor.action_resolved.emit(true)

func finish_balance() -> void:
	if not balance:
		return
	balance.phase = Balance.Phase.FINISHED
	cancel()

func _resolve_struggle_zone() -> void:
	var game := balance
	_resolve_escape(slot, method, game)
	if balance != game or body.binding_at(slot) != target or target.struggle_damage_limit(actor.struggle_strength_at(slot)) <= 0.0:
		game.phase = Balance.Phase.FINISHED

func _resolve_escape(point: StringName, way: Binding.Method, result: Balance = null, grade := Slip.Grade.CLEAN) -> bool:
	return body.resolve_escape(point, way, actor.struggle_strength_at, _resolution_dexterity, result, grade)

func _pay_qte(cost: float, factor := 1.0 + Terms.factor("effort")) -> void:
	# Resource changes from this payment are emitted synchronously, including interruptions.
	paying_qte_stamina = true
	var paid: float = actor.spend_stamina(cost * factor)
	paying_qte_stamina = false
	if paid > 0.0:
		qte_stamina_spent.emit(paid)
	if actor.locked or actor.qte_interrupt_left > 0.0 or Effects.on(&"escape") or Effects.on(&"uninterrupted"): return
	var chance: float = actor.pleasure.release_chance(paid)
	if chance > 0.0 and actor.pleasure.rng.randf() < chance:
		actor.interrupt_qte()

func release_qte_input() -> bool:
	var game: Variant = balance if balance else slip_round
	if not game or (balance and balance.phase == Balance.Phase.FINISHED) or (slip_round and slip_round.finished()):
		return false
	if not game.held.has(true):
		return false
	for side in 2:
		if game.held[side]:
			game.press(side, false)
			forced_release.emit(side)
	qte_interrupted.emit()
	return true

func _resolve_slip(grade: Slip.Grade) -> void:
	if body.binding_at(slot) != target or not target or slip_round.finished():
		cancel()
		return
	_resolve_escape(slot, method, null, grade)
