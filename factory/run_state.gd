extends RefCounted
const K9Save = preload("res://mods/k9/save_codec.gd")

const Terms := preload("res://factory/terms.gd")

const Alert := preload("res://factory/alert_rules.gd")
const Round := preload("res://player/balance_struggle.gd")
const Slip := preload("res://player/slip_practice.gd")
const PickTrial := preload("res://factory/lockpick_trial.gd")
const Slots := preload("res://factory/save_slots.gd")
const Items := preload("res://factory/save_items.gd")
const Body := preload("res://player/body_parts.gd")
const Binding := Body.Binding
const Upper := Binding.Upper
const Hinge := preload("res://factory/hinged_door.gd")
const Track := preload("res://cabinet_track.gd")
const Pickup := preload("res://factory/item_pickup.gd")
const Openable := preload("res://factory/openable.gd")
const ReaderDoor := preload("res://factory/access_door.gd")
const CapsuleFlight := preload("res://factory/capsule_flight.gd")
const Bolt := preload("res://factory/magic_bolt.gd")
const FLIGHT := ["gun_rank","wave","interceptions","windup","global_position","direction","charge","damage","_remaining","_trail"]
const Survey := preload("res://factory/save_survey.gd")

const VITALS := ["starlight","miracle_time","finale_time","finale_axis","focus_active","dodge_ready","sage_ready","orb_ready","orb_clock","mana","mana_stored","mana_refill_limit","mana_clock","stamina","exhausted",
	"muscle_uses","invisible_left","invisible_cooldown","spell_cooldowns","sage_cooldowns","jump_preparation","reverse_mode","_prefer_hop","_free_hop","_prefer_scoot","bounce_left","vibration_pause_left","qte_interrupt_left","qte_input_left"]
const MOTION := ["posture_target","posture_progress","_quick_rise","_pending_posture","_hop_supported","_hop_sprinting","_travel_reported",
	"windup_elapsed","_hop_chain_started","_stick_grace_left"]
const BALANCE := ["added","idle","extra_letters","sequence","cursor","remaining"]
const HOLD := ["_hold_source","_hold_slot","_held_seconds","_nudging","_hold_relocates","_mouse_drag"]
const STEP := ["active","cooldown","phase","_direction","_distance","_travelled","_cost","_duration","_grounded"]
const BED_MOVE := ["transferring","elapsed","retreat","travel_direction"]
const TRANSFER := ["_transfer_source","transfer_destination","transfer_progress"]
const FIELD_ACTION := ["slot","method","progress","_base_duration","_tool_source","_channel_oiled","_channel_started","_muscle_used"]
const CAST := ["_paid_mana","_cast_remote_unlock","_arm_method","_arm_chance","cast_progress","_cast_location","_cast_slot","bolt_charge","bolt_front","bolt_aim"]
const TECHNIQUES := ["rounds","reloading","burst_index","reset_left","spread_state","ranged","empowered","swing_ranged","swing_strong","wave_left","punch_left","kick_left","kick_duration","swing","swing_left","swing_angle","swing_reach","hand_side"]
const EFFECTS := ["value","_decay_wait","mark_left","lock_left","lock_duration","climax_count","voice","voice_masked","voice_window","voice_stop","after_left","_next_after","calm_left","calm_rate"]
const WEAR := ["worn_fit","navy","dildo_gag","has_lock","max_durability","durability","slip_max_durability","slip_durability","oiled_slips"]
const UNIT := ["repair_count","repair_left","boot_left","bonus_claimed","reinforcement","retire_left","recoil","provoked_chase","direct_chase","position","rotation","health","mode","sensed_cargo","stock","reload_left","sight_cooldown","reported_sighting","pursuing_decoy",
	"spotted_for","memory_left","last_seen","noise_epoch","sound_origin","_look_time","_blocked_time","hunt_route","hunt_stop","hunt_lap","hunt_anchor","attack_wait","_box_remote",
	"down_left","down_duration","_tilt","_distance","flight_height","retaliate_left","decoy_checked"] + preload("res://factory/patrol.gd").DAZZLE_FIELDS
const SHIFT := ["special_wait","_quiet_seconds","_noise_cooldown","_noise_epoch","_passed_last_check","_cards_issued","_dispatch_origin","_summon_left","_inspection_left","_hunt_active","_visit","_visit_time","_scan_decoy","_handover_left",
	"_last_count","_last_locks","_recovering","_summon_for_custody","_missing_reported","_watch_available"]

static func _take(obj, names: Array) -> Dictionary:
	var result := {}
	for field in names:
		var value: Variant = obj.get(field)
		result[field] = value.duplicate() if value is Dictionary else value
	return result

static func _put(obj, names: Array, values: Dictionary) -> void:
	for field in names:
		if values.has(field):
			var value: Variant = values[field]
			obj.set(field,value.duplicate() if value is Dictionary else value)

static func blocked(stage, automatic := false) -> String:
	if stage.has_method("capture_home"): return "下床后可存档" if stage.getting_up else ""
	if stage.hardcore and not automatic: return "硬核模式无法手动存档"
	var p = stage.player
	var e = stage.get_node("PatrolEncounter")
	if stage.escaped:
		return "本局已结束"
	if p.being_escorted and not e._carrier:
		return "收押结束后可存档"
	return ""

static func capture(stage) -> Dictionary:
	return _snapshot(stage,false)

static func _snapshot(stage, automatic: bool) -> Dictionary:
	var game: Slots.Session = stage.player.build.progress._ledger.session
	if game != Slots.Session.current: return {}
	# Home and paused saves can precede the next live balance check.
	if game: stage.player.build.progress.check_balance()
	var data := _capture(stage,automatic)
	if game and not data.is_empty():
		game.files.progress.escape["play_seconds"] = game.play_seconds
		data.profile = game.files.duplicate(true)
	return data

# New games and loaded saves own a session. Editor previews have no save destination.
static func autosave(stage, leaving := false) -> String:
	if not Slots.Session.current or not Slots.Session.current.number: return ""
	if not stage.has_method("capture_home") and (stage.debug_factory or (stage.hardcore and not leaving)): return ""
	var reason := blocked(stage,true)
	if not reason.is_empty(): return reason
	if not Slots.save_auto(_snapshot(stage,true),leaving): return "自动存档失败，请重试"
	return ""

static func _capture(stage, automatic := false) -> Dictionary:
	if stage.has_method("capture_home"): return stage.capture_home()
	if stage.hardcore and not automatic: return {}
	var p = stage.player
	var book := Items.new(stage)
	var data := {"time":Time.get_datetime_string_from_system(false,true),"debug":stage.debug_factory,"id":p.build.progress.run_id,
		"custody_count":stage.custody_count,"hardcore":stage.hardcore,
		"term_revision":0 if Terms.old_run() else Terms.REVISION,"terms":Terms.active,"term_progress":Terms.counters,"initial_alert":stage.initial_alert,"run_seconds":stage.run_seconds,"primary_family":p.body.primary_family,"binding_revision":Slots.BINDING_REVISION,
		"room":stage.get_node("Floor").location_at(p.position),"seed":stage.run_seed,"scene_seed":stage.scene_seed,"vault_seed":stage.vault_seed,"layout_revision":stage.layout_revision,
		"build":{"skill_revision":Slots.SKILL_REVISION,"extra_slots":p.build.extra_slots,"extra_spell_slots":p.build.extra_spell_slots,"skills":p.build.skills.duplicate(),"points":p.build.points,"exchanged":p.build.exchanged,"sensitivity":p.build.sensitivity,"spells":[]}}
	var profile_slot: int = p.build.progress.slot
	if profile_slot != 0: data.slot = profile_slot
	if profile_slot == 1: data.preset = true
	if not p.build.progress.profile_id.is_empty(): data.profile_id = p.build.progress.profile_id
	if Terms.rank(K9Save.K.KEY):
		data.k9 = {"version": K9Save.VERSION, "prone": p.get_meta(&"k9_prone", false), "ack": p.get_meta(&"k9_ack", false)}
	# Keep the active rank with the run so a saved finale can resume independently.
	var miracle_rank: int = p.build.skill(&"miracle")
	if miracle_rank: data.build.skills[&"miracle"] = miracle_rank
	for spell in p.build.loadout:
		data.build.spells.append(spell.id)
	data.pickup_lines = stage.get_node("Overlay/Location").hero_voice.pickup_lines.duplicate()
	data.actor = _actor(p)
	if p.seat:
		data.actor.seat = stage.stools.find(p.seat)
		data.actor.on_stool = p.on_stool
	data.world = _world(stage,book)
	data.shift = _shift(stage,book)
	data.directions = stage.perception.directions.save(stage)
	data.items = book.capture(stage)
	var pending: Dictionary = p.crouch_pickup
	if not pending.is_empty() and p.inventory.selected == pending.selected:
		if pending.item and book.ids.has(pending.item):
			data.crouch_pickup = {"item":book.ids[pending.item], "slot":pending.slot}
		elif is_instance_valid(pending.target) and pending.target is Track:
			data.crouch_pickup = {"door":stage.openables.find(pending.target), "slot":pending.slot, "drag":pending.source == &"move_to_pointer"}
			if stage.quick_open.tapped(pending.target): data.crouch_pickup.quick = true
	if is_instance_valid(stage.quick_open.browsing):
		data.quick_browsing = stage.containers.find(stage.quick_open.browsing)
	var feedback = stage.get_node("Overlay/Location").feedback
	if feedback and feedback.pending_delay() >= 0.0: data.splash_delay = feedback.pending_delay()
	data.survey = Survey.capture(stage,book)
	var pick = stage.get_tree().get_first_node_in_group(&"active_lockpick")
	if pick:
		data.pick = _take(pick,PickTrial.FIELDS)
	var trial = stage.get_node("Overlay/Location/StruggleTrial")
	# Equipment can cancel an action one frame before its board closes.
	# Only a finished struggle summary may outlive its action.
	if trial.live and trial.shade.visible and (trial.binding == p.escape.target or (trial.round_state and trial.round_state.phase == Round.Phase.FINISHED)):
		var slip = trial.slip_board.trial
		var game = slip if slip else trial.round_state
		data.trial = {"slot":trial.target_slot,"sheet":trial.inspector.backdrop.visible,
			"slip":slip != null,"start":trial._slip_start,"rng":game._rng.state,
			"sources":trial.sources,"released":trial.released_until_up,
			"state":_take(game,Slots.SLIDE if slip else Slots.PULL)}
		if trial.binding != p.body.binding_at(trial.target_slot):
			data.trial.removed = _binding_state(trial.binding,data.trial)
	if p.escape.target:
		data.action = _take(p.escape,FIELD_ACTION)
		data.action.muscle = p.muscle_active
		data.action.hesitation_checked = p.escape._hesitation_checked
		if p.escape.bead_steps:
			data.action.bead_pull = _take(p.escape,Slots.BEAD_PULL)
		if pick and trial.inspector.backdrop.visible:
			data.action.sheet = true
		if p.escape._tool:
			data.action.tool = book.ids[p.escape._tool]
			if p.escape.suit_hand_site: data.action.suit_hand_site = p.escape.suit_hand_site
	if p.inventory.handle_slot >= 0:
		data.grip = {"door":stage.openables.find(stage._gripped_fixture()),"slot":p.inventory.handle_slot,
			"offset":p._contact_offset,"aim":p._grip_aim_rotation,"drag":p._drag_goal.is_valid()}
		if stage.quick_open.tapped(stage._gripped_fixture()):
			data.grip.quick_lowered = stage.quick_open.crouched
	if is_instance_valid(stage.hold_target) and not stage.hold_target.is_queued_for_deletion():
		data.hold = _take(stage,HOLD)
		if stage.hold_target == stage.supplies:
			# A transfer can invalidate a use between input and the next hold tick.
			if book.ids.has(stage.supplies.item) and stage.supplies.valid_slot() == stage._hold_slot:
				data.hold.supply = stage.supplies.save_contact(book)
			else:
				data.erase("hold")
		elif stage.hold_target is Openable:
			data.hold.door = stage.openables.find(stage.hold_target)
		elif stage.hold_target is Pickup:
			data.hold.pickup = stage.pickups.find(stage.hold_target)
		else:
			data.hold.box = stage.containers.find(stage.hold_target)
			data.hold.contact = stage.hold_target.selected_contact
			data.hold.item = book.ids.get(stage._hold_item,0)
	if p.casting:
		data.cast = _take(p,CAST)
		data.cast.spell = p.casting.id
		if p.casting_scene_unlock():
			data.cast.door = stage.openables.find(p.casting_fixture())
		elif p.casting == p.BOLT and is_instance_valid(p._cast_target):
			data.cast.target = stage.get_node("PatrolEncounter").saved_enemies().find(p._cast_target)
	# Survey rows, traps and loadout collections still belong to the live scene.
	return data.duplicate(true)

# The build must be installed before the player and HUD enter the tree.
static func prepare(stage) -> void:
	var tree: SceneTree = stage.get_tree()
	var body = stage.get_node("Player/BodyParts")
	var actor = stage.get_node("Player")
	Terms.install()
	if tree.has_meta(Terms.PENDING):
		if not stage.debug_factory: Terms.install(tree.get_meta(Terms.PENDING))
		tree.remove_meta(Terms.PENDING)
	if not tree.has_meta(Slots.PENDING):
		actor.build.progress.run_id = Crypto.new().generate_random_bytes(16).hex_encode()
		# Snapshot the override even when the selected alert is already 100.
		stage._fixed_opening = actor.build.progress.opening_locked()
		stage.initial_alert = Alert.initial
		stage.hardcore = Alert.hardcore_requested and not stage.debug_factory and Alert.tier_for(stage.initial_alert) >= 2
		var opening:=Alert.new()
		opening.value=stage.initial_alert
		var choices:=Terms.active.duplicate()
		stage.run_seed = tree.get_meta(Terms.DRAFT_SEED) if tree.has_meta(Terms.DRAFT_SEED) else randi()
		opening.configure_departure(actor.build,stage.run_seed)
		opening.prune(choices)
		Terms.install(choices)
		if tree.has_meta(Terms.DRAFT_SEED): tree.remove_meta(Terms.DRAFT_SEED)
		stage.vault_seed = stage.run_seed
		body.primary_family = Binding.Family.ROPE if stage.run_seed & 1 else Binding.Family.LEATHER
		return
	var data: Dictionary = tree.get_meta(Slots.PENDING)
	tree.remove_meta(Slots.PENDING)
	# Resumed runs always credit the profile that created them.
	var want := Slots.Progress.run_slot(data)
	Slots.Progress.active_slot = want
	if actor.build.progress.slot != want or actor.build.progress.profile_id != data.get("profile_id",""): actor.build = actor.Talents.new()
	stage.layout_revision = data.layout_revision
	stage.resume_data = data
	Terms.install(data.get("terms",{}),data.get("term_progress",{}),data.get("term_revision",0)==0)
	stage.run_seconds = data.get("run_seconds", 0.0)
	stage.custody_count = data.get("custody_count", 0)
	stage.initial_alert = data.get("initial_alert", 0)
	stage.hardcore = data.get("hardcore",false)
	Alert.hardcore_requested = false
	stage.run_seed = data.seed
	stage.vault_seed = data.get("vault_seed", data.seed)
	body.primary_family = data.get("primary_family", Binding.Family.LEATHER)
	var p = actor
	p.build.progress.run_id = data.id
	p.build.points = data.build.points
	p.build.skills = data.build.get("skills",{}).duplicate()
	# Older saves kept transformation in the equipped list. Preserve its rank only.
	if p.build.skills.has(&"miracle"):
		var rank: int = p.build.skills[&"miracle"]
		p.build.skills.erase(&"miracle")
		if rank == p.build.progress.skill_level(&"miracle"): p.build.rank_choices.erase(&"miracle")
		else: p.build.rank_choices[&"miracle"] = rank
	p.build.exchanged = data.build.get("exchanged", 0)
	p.build.sensitivity.assign(data.build.sensitivity)
	p.build.extra_spell_slots = data.build.get("extra_spell_slots",0)
	p.build.restore_slots(data.build.get("extra_slots",0))
	p.build.restore_spells(data.build.spells)

static func restore(stage) -> void:
	var data: Dictionary = stage.resume_data
	stage.resume_data = {}
	var book := Items.new(stage)
	if not _matches(stage,data,book):
		stage.get_tree().set_meta(&"load_error","存档与当前地图不匹配")
		stage.get_tree().change_scene_to_file.call_deferred("res://factory/title_screen.tscn")
		return
	# Legacy handcuffs allowed oil and slipping. Cancel only those pending
	# attempts, leaving the held tool, stamina and valid unlocks untouched.
	if data.has("action") and data.action.slot == &"wrist" and data.actor.wear[&"wrist"].kind == Binding.Kind.HANDCUFFS:
		if data.action.method in [Binding.Method.SLIP,Binding.Method.OIL]:
			data.erase("action")
			data.erase("trial")
	if data.get("pickup_lines") is Dictionary:
		stage.get_node("Overlay/Location").hero_voice.pickup_lines = data.pickup_lines.duplicate()
	_restore_actor(stage.player,data.actor)
	if data.has("k9"):
		stage.player.set_meta(&"k9_ack", data.k9.ack)
		if data.k9.prone and stage.player.body.K9.active(stage.player.body):
			stage.player.k9_prone = true
			stage.player.apply_fitted_posture(stage.player.Posture.SUPINE, stage.player.global_position)
	book.restore(stage,data.items)
	_restore_world(stage,book,data.world)
	if data.actor.has("seat"):
		stage.player.attach_seat(stage.stools[data.actor.seat], data.actor.on_stool)
		stage.player.inventory.apply_posture(stage.player._held_heights())
	restore_hooks(stage.player,data.actor)
	_restore_shift(stage,data.shift,book)
	_restore_actions(stage,data,book)
	# The camera is a player child. Keep its local offset for the side panel and dock.
	stage.camera.align()
	stage.camera.reset_smoothing()
	stage.camera.force_update_scroll()
	Survey.restore(stage,book,data.survey)
	# Legacy casts are prepaid. Contact can only be inferred after restoring the view.
	var caster = stage.player
	if caster.casting == caster.Talents.REMOTE and not data.cast.has("_cast_remote_unlock"):
		caster._cast_remote_unlock = caster.unlock_cost(caster.UNLOCK, caster._cast_slot, caster._cast_target) < 0
	stage.perception.directions.restore(stage,data.get("directions",{}))
	# Legacy saves can still target deployed turrets. Resolve indices before retiring them.
	var encounter = stage.get_node("PatrolEncounter")
	if encounter.iron_unit and encounter.iron_unit.health == 0:
		encounter.clear_iron_turrets()
	var uses: int = data.actor.values.get("blade_uses",0)
	if uses > 0 and not stage.player.has_magic_knife():
		stage.player.conjure_knife(uses)
	stage._refresh_counter()
	stage.mission._update_goal()
	var feedback = stage.get_node("Overlay/Location").feedback
	if feedback and data.get("splash_delay") is float: feedback.restore(data.splash_delay)
	stage.minimap.follow(stage.player.position,stage.player.marker.global_rotation)

# Rebind to the restored objects without replaying action requests or costs.
static func _restore_actions(stage, data: Dictionary, book: Items) -> void:
	var p = stage.player
	var sheet = stage.get_node("Overlay/Location/BodyInspector")
	# A resumed pick trial pauses the world before the tool can recheck the obsolete lock.
	if data.has("pick") and data.pick.door_index < 0 and data.action.slot == &"mouth":
		if not p.body.binding_at(&"mouth").has_lock:
			data.erase("action")
			data.erase("pick")
	if data.has("action"):
		var action: Dictionary = data.action
		p.escape.suit_hand_site = action.get("suit_hand_site",&"")
		sheet._select(action.get("suit_hand_site",action.slot))
		_put(p.escape,FIELD_ACTION,action)
		p.escape._hesitation_checked = action.get("hesitation_checked", false)
		p.escape.target = p.body.binding_at(action.slot)
		p.muscle_active = action.muscle
		if action.slot == Binding.BEADS and action.get("method") == Binding.Method.UNTIE:
			# Legacy saves only recorded completed pulls in the equipment durability.
			if action.has("bead_pull"):
				_put(p.escape,Slots.BEAD_PULL,action.bead_pull)
			else:
				p.escape.bead_steps = p.escape.target.bead_count()
				p.escape.progress = 0.0
				if not p.muscle_active and p.muscle_uses > 0:
					p.muscle_active = true
					p.escape._muscle_used = false
		p.escape._tool = book.pool[action.get("tool",0)]
		if p.escape._tool_source == p.escape.MAGIC_SOURCE:
			p.escape.telekinesis.restore_origin(stage, p.escape._tool)
		if not data.has("trial"):
			if action.get("sheet",false):
				sheet.launcher.hide()
				sheet.backdrop.show()
			sheet.begin_field_read()
			sheet._refresh_selected()
	elif data.has("cast") and data.cast._cast_slot != &"":
		sheet._select(data.cast._cast_slot)
	var actor: Dictionary = data.actor
	_put(p,MOTION,actor.get("motion",{}))
	if data.has("crouch_pickup") and p.posture_target == p.Posture.CROUCHING:
		var request: Dictionary = data.crouch_pickup
		var id: int = request.get("item",0)
		if request.has("door"):
			var drawer = stage.openables[request.door]
			if drawer is Track and drawer.needs_crouch(p) and (request.slot == p.inventory.selected or drawer.grip_slot(p) == request.slot):
				p.crouch_pickup = {"target":drawer, "item":null, "slot":request.slot, "selected":p.inventory.selected,
					"source":&"move_to_pointer" if request.drag else &"interact"}
				if is_same(request.get("quick"),true): stage.quick_open.begin(drawer,&"",-1,true)
		elif id > 0 and id < book.pool.size() and p.inventory.is_hand(request.slot):
			var item := book.pool[id]
			for box in stage.containers:
				if box.loot.has(item):
					p.crouch_pickup = {"target":box, "item":item, "slot":request.slot, "selected":p.inventory.selected}
					break
			if p.crouch_pickup.is_empty():
				for pickup in stage.pickups:
					if pickup.item == item:
						p.crouch_pickup = {"target":pickup, "item":item, "slot":request.slot, "selected":p.inventory.selected}
						break
	_put(p.step,STEP,actor.get("step",{}))
	if actor.has("bed_move"):
		_put(p.bed,BED_MOVE,actor.bed_move)
	if actor.has("transfer"):
		_put(p,TRANSFER,actor.transfer)
		p._transfer_outgoing = p.inventory.item_at(p._transfer_source)
		p._transfer_returning = p.inventory.item_at(p.transfer_destination)
	if data.has("grip"):
		var grip: Dictionary = data.grip
		var door = stage.openables[grip.door]
		door.attach_grip(p,grip.slot)
		p.marker.global_rotation = actor.heading
		p._contact_offset = grip.offset
		p._grip_aim_rotation = grip.aim
		if grip.get("quick_lowered") is bool:
			stage.quick_open.begin(door,&"",-1,grip.quick_lowered)
		if grip.drag:
			p.begin_handle_drag(door.pointer_destination,Vector2.ZERO,door.mouse_swivel)
			p._drag_needs_origin = true
	# Never synthesize a held key when loading from the title screen.
	var browsing = data.get("quick_browsing",-1)
	if browsing is int and browsing >= 0 and browsing < stage.containers.size():
		stage.quick_open.browsing = stage.containers[browsing]
	if data.has("hold"):
		_restore_hold(stage,book,data.hold)
	p.bells.restore(actor.get("bell_hand", -1))
	if data.has("trial"):
		_restore_trial(stage,sheet,data.trial)
	if data.has("pick"):
		var pick: Dictionary = data.pick
		if pick.door_index >= 0:
			stage.begin_door_pick(stage.openables[pick.door_index],pick.tool_slot,pick)
		else:
			p.escape.begin_pick(pick)
	if not data.has("cast"):
		return
	var cast: Dictionary = data.cast
	# A legacy spell trimmed by the new reserve can finish its already-started cast.
	var spells: Array = p.build.loadout
	if data.build.get("skill_revision",0) < Slots.SKILL_REVISION and p.build.skills.has(&"firearms"):
		spells = p.Talents.spells_from_ids(data.build.spells)
	var spell = p.Talents.find(str(cast.spell))
	if spell in p.Talents.BASICS + spells: p.casting = spell
	p._paid_mana = 0
	_put(p,CAST,cast)
	if p.casting == p.Talents.BLADE:
		p._cast_slot = &""
	if cast.get("door",-1) >= 0:
		p._cast_target = stage.openables[cast.door]
	elif cast.get("target",-1) >= 0:
		p._cast_target = stage.get_node("PatrolEncounter").enemies[cast.target]
	elif p._cast_slot != &"":
		p._cast_target = p.body.binding_at(p._cast_slot)
	stage.spell_fx.sync_cast()

# Reconnect scoring before the board listens. Restoring never starts or settles a new attempt.
static func _restore_trial(stage, sheet, saved: Dictionary) -> void:
	var trial = stage.get_node("Overlay/Location/StruggleTrial")
	var escape = stage.player.escape
	var item = _binding(saved.removed,_upper_rope(saved)) if saved.has("removed") else stage.player.body.binding_at(saved.slot)
	if not escape.target:
		# A detached summary still names the rope, but its empty row is hidden.
		var hidden_wrist: bool = saved.slot == Upper.WRIST_SLOT and not stage.player.body.is_worn(Upper.WRIST_SLOT)
		sheet._select(&"wrist" if hidden_wrist else saved.slot)
	if saved.sheet:
		sheet.launcher.hide()
		sheet.backdrop.show()
	var state: Dictionary = saved.state
	if saved.slip:
		var slip := Slip.new(item,state.dexterity,0)
		_put(slip,Slots.SLIDE,state)
		slip._rng.state = saved.rng
		escape.bind_slip(slip)
		trial.present_round(saved.slot,item,null,slip)
		trial._slip_start = saved.start
	else:
		var game := Round.new(item,state.strength,0,state.dexterity)
		_put(game,Slots.PULL,state)
		game._rng.state = saved.rng
		if game.phase != Round.Phase.FINISHED:
			escape.bind_balance(game)
		trial.present_round(saved.slot,item,game,null)
	trial.sources = saved.sources
	trial.released_until_up = saved.released
	trial.resume_from_menu()

static func _matches(stage,data: Dictionary,book: Items) -> bool:
	var w: Dictionary = data.world
	if w.has("exit_circle") and not stage.exit_circle.accepts(w.exit_circle): return false
	if data.shift.turrets.size() != stage.get_node("PatrolEncounter").turrets.size(): return false
	if w.has("hooks"):
		if not w.hooks is Array or w.hooks.size() != stage.deployments.fixed_hooks: return false
		for i in w.hooks.size():
			var hook = stage.player.hook_sources[i]
			var value = w.hooks[i]
			if not value is float or not is_finite(value) or value < 0 or value > hook.CAPACITY[hook.quality]: return false
	if w.has("stools") and w.stools.size() != stage.stools.filter(func(stool): return not stage.deployments.placed.has(stool)).size(): return false
	if w.boxes.size() != stage.containers.size() or w.doors.size() != stage.openables.size() or w.springs.size() != stage.mana_springs.size():
		return false
	for index in w.get("lines",{}).get("seals",{}):
		var door=stage.openables[index]
		if door is ReaderDoor or door==stage.cell_gate or not stage.new_doors.has(door):return false
	var memory = stage.get_node("RoomSight").memory
	if not stage.deployments.matches(w,memory.bounds): return false
	if not memory.bounds.has_point(data.actor.position) or data.survey.rows.size() != memory.image.get_height():
		return false
	for at in w.get("stools", []):
		if not memory.bounds.has_point(at): return false
	for id in Items.knife_ids(data.items):
		if id < book.pool.size(): return false
	if data.items.records.size() < book.pool.size()-1 or data.items.sites.size() != stage.crevices.size() or w.vents.size() != stage.ducts.size():
		return false
	for i in w.boxes.size():
		if w.boxes[i].at != stage.containers[i].position or w.boxes[i].kind != stage.containers[i].kind:
			return false
	for i in w.springs.size():
		if w.springs[i][0] != stage.mana_springs[i].rolled_position:
			return false
	return true

static func _binding_state(item: Binding, section: Dictionary) -> Dictionary:
	var row := _take(item,WEAR)
	if item.tamper_tag: row.tamper_tag = true
	if item.was_cut: row.was_cut = true
	if item.wet_left > 0.0: row.wet_left = item.wet_left
	if item.bead_return.z >= 0.0: row.bead_return = item.bead_return
	if item.charm:
		row.charm = item.charm
		row.charm_elapsed = item.charm_elapsed
	if item.storage_gains: row.storage_gains = item.storage_gains.duplicate()
	if item.upper_rope and not section.has("upper_rope"):
		var rope := item.upper_rope
		section.upper_rope = Vector3i(rope.front,rope.back,rope.grade)
	if item.leaking: row.leaking = true
	if item.zipper_open: row.zipper_open = true
	if item.liner: row.liner = _binding_state(item.liner, section)
	if item.kind == Binding.Kind.LATEX_SUIT: row.suit_locks = item.suit_locks
	K9Save.tag(row, item)
	if item.trait_of("egg_slot"): row.egg_site = item.egg_site
	if item.motor: row.motor = item.motor.snapshot()
	if item.shock: row.shock = item.shock.snapshot()
	row.kind = item.kind
	row.level = item._practice_level
	row.advanced = item.advanced
	return row

static func _bindings(worn: Dictionary, section: Dictionary, active := {}) -> Dictionary:
	var result := {}
	for slot in worn:
		var item: Binding = worn[slot]
		if item.gear and slot != item.gear.covered[0]:
			continue
		var row := _binding_state(item,section)
		if active.has(item):
			row.timing = _take(active[item],["spent","elapsed","stamina_interval"])
		result[slot] = row
	return result

# Live gear, inspection snapshots and detached QTE results own separate sets.
static func _upper_rope(section: Dictionary) -> Upper:
	if not section.has("upper_rope"): return null
	var methods: Vector3i = section.upper_rope
	return Upper.new(methods.x,methods.y,methods.z)

static func _binding(row: Dictionary, rope: Upper = null) -> Binding:
	var item:= Binding.new(row.kind, row.level, row.advanced, row.get("k9_spec", ""))
	item.tamper_tag = row.get("tamper_tag",false)
	item.was_cut = row.get("was_cut",false)
	if item.kind == Binding.Kind.UPPER_ROPE: item.upper_rope = rope
	if item.kind == Binding.Kind.LATEX_SUIT_II:
		if row.get("leaking",false):
			item.puncture()
			item.durability = row.durability
		return item
	if item.kind == Binding.Kind.LATEX_SUIT:
		# Old saves had one garment-wide lock and mutable wear.
		item.suit_locks = row.get("suit_locks", 3 if row.has_lock else 0)
		return item
	_put(item,WEAR,row)
	if not row.has("worn_fit"):
		# Older saves only know the fit at save time.
		item.worn_fit = Vector2(item.durability,item.slip_durability)
	_put(item,["charm","charm_elapsed","wet_left","bead_return"],row)
	if row.has("storage_gains"): item.storage_gains.assign(row.storage_gains)
	# An unlocked shackle has already fallen off and cannot be in a worn snapshot.
	if item.trait_of("key_only") and not item.trait_of("hand_fastening"):
		item.has_lock = true
		item.slip_max_durability = 0.0
		item.slip_durability = 0.0
		item.oiled_slips = 0
	if row.has("liner"): item.liner = _binding(row.liner)
	item.zipper_open = item.trait_of("zipper") > 0 and row.get("zipper_open", false)
	item.egg_site = row.get("egg_site", &"")
	if item.motor and row.has("motor"): item.motor.restore(row.motor)
	if item.shock and row.has("shock"): item.shock.restore(row.shock)
	return item

static func residence_wear(body: Body, stage := -1) -> Dictionary:
	var data := {"family":body.primary_family}
	_capture_wear(body,data)
	if stage >= 0:
		data.stage = stage
		# Factory hooks and stored items stay behind. Do not unfasten a worn thigh strap.
		if data.wear.has(Binding.BEADS): data.wear[Binding.BEADS].erase("bead_return")
		if data.wear.has(&"thigh_root"): data.wear[&"thigh_root"].erase("storage_gains")
		# At home the reinforced material term is gone. Keep the fraction left after puncturing.
		var suit: Dictionary = data.wear.get(Binding.SUIT_FRONT,{})
		if suit.get("leaking",false):
			var maximum: float = Binding.Traits.row(suit.kind).durability
			suit.durability = minf(suit.durability / suit.max_durability,Binding.FITTED_RATIO) * maximum
			suit.max_durability = maximum
	return data

static func _capture_wear(body: Body, data: Dictionary) -> void:
	data.wear = _bindings(body._worn,data,body.active_gear)
	var checkpoint := body.slip_checkpoint()
	if checkpoint: data.last_slip = checkpoint

static func _actor(p) -> Dictionary:
	var data := {"position":p.global_position,"heading":p.marker.global_rotation,"posture":p.posture,
		"bed":p.bed.on_surface,"overdrive_left":p.overdrive_left,"energy_left":p.energy_left,"hypnosis":p.hypnosis.snapshot(),"values":_take(p,VITALS),"effects":_take(p.pleasure,EFFECTS),
		"balance":_take(p.balance,BALANCE),
		"cooldowns":_take(p.techniques,TECHNIQUES),"step":_take(p.step,STEP),"motion":_take(p,MOTION),
		"rng":[p.spell_rng.state,p.pleasure.rng.state,p.balance.rng.state]}
	var tolerance: Dictionary = p.pleasure.tolerance_snapshot()
	if not tolerance.is_empty(): data.effects.tolerance = tolerance
	if p.bells.hand >= 0: data.bell_hand = p.bells.hand
	_capture_wear(p.body,data)
	if p.brace_times: data.brace_times = p.brace_times.duplicate()
	if p.zipper_hook:
		data.zipper = {"slot":p.zipper_hook._slot, "index":p.hook_sources.find(p.zipper_hook), "height":p.zipper_hook.initial_height, "origin":p.zipper_hook.pull_origin,"bead_start":p.zipper_hook.bead_start}
	for point in Binding.HOOK_ASSISTS:
		var strap = p.body.binding_at(point)
		if strap and strap.hook_assisted:
			data.wear[point].hook_index = p.hook_sources.find(strap.assist_hook)
	if p.transfer_destination >= 0:
		data.transfer = _take(p,TRANSFER)
	if p.bed.transferring:
		data.bed_move = _take(p.bed,BED_MOVE)
	return data

static func restore_wear(body: Body, data: Dictionary) -> void:
	body._worn.clear()
	body.active_gear.clear()
	body._timed_gear.clear()
	var rope := _upper_rope(data)
	var sites: Array = data.wear.keys()
	if sites.has(Binding.PLUG_CORE):
		sites.erase(Binding.PLUG_CORE)
		sites.append(Binding.PLUG_CORE)
	if sites.has(Binding.MUZZLE):
		sites.erase(Binding.MUZZLE)
		sites.append(Binding.MUZZLE)
	if sites.has(Binding.WAND):
		sites.erase(Binding.WAND)
		sites.append(Binding.WAND)
	for slot in sites:
		var row: Dictionary = data.wear[slot]
		var item := _binding(row,rope)
		body.install_binding(slot, item, true)
		if row.has("timing") and body.active_gear.has(item):
			var gear: Binding.SensitiveEquipment = body.active_gear[item]
			_put(gear,["spent","elapsed"],row.timing)
			# Older saves counted six stamina per pulse. Preserve partial progress.
			var previous_interval := float(row.timing.get("stamina_interval", 6.0))
			if gear.has_tension and previous_interval > 0.0 and previous_interval != gear.stamina_interval:
				gear.spent *= gear.stamina_interval / previous_interval
	if data.get("nipple_rings",false) and not body.nipple_rings:
		body.install_binding(&"nipples",Binding.new(Binding.Kind.VIBRATION_RING))
	body.restore_slip_checkpoint(data.get("last_slip",{}))
	var sleeve = body.binding_at(&"armbinder")
	if sleeve and sleeve.trait_of("sleeve"):
		for point in body.BAND_SITES:
			if body.is_worn(point):
				sleeve.reinforcements.append(body.binding_at(point))
	if data.has("vibration_cd") and body.motor:
		body.motor.start_interrupt_cd = data.vibration_cd[0]
		body.motor.pulse_interrupt_cd = data.vibration_cd[1]

static func restore_hooks(p, actor: Dictionary) -> void:
	for slot in actor.wear:
		var index: int = actor.wear[slot].get("hook_index", -1)
		if index >= 0 and index < p.hook_sources.size():
			p.hook_sources[index].attach(p, slot, true)
	if actor.has("zipper"):
		var latch: Dictionary = actor.zipper
		var hooks: Array = p.hook_sources
		if latch.index >= 0 and latch.index < hooks.size():
			var hook = hooks[latch.index]
			if hook.attach(p, latch.get("slot", &"armbinder"), true):
				hook.initial_height = latch.height
				hook.pull_origin = latch.origin
				hook.bead_start = latch.get("bead_start",hook.bead_start)

static func _restore_actor(p, data: Dictionary) -> void:
	var body = p.body
	restore_wear(body,data)
	p.brace_times.assign(data.get("brace_times",{}))
	p.miracle_time = data.values.get("miracle_time",0.0)
	body.miracle_rank = maxi(1,p.build.skill(&"miracle")) if p.miracle_time > 0 else 0
	p.overdrive_left = data.get("overdrive_left", 0.0)
	p.energy_left = data.get("energy_left", 0.0)
	p.hypnosis.restore(data.get("hypnosis", {}), body.binding_at(&"eyes"))
	body.settle_equipment()
	p.marker.global_rotation = data.heading
	p.bed.on_surface = data.bed
	p.apply_fitted_posture(data.posture,data.position)
	p.sync_skill_room()
	p.pleasure.set_block_signals(true)
	_put(p.pleasure,EFFECTS,data.effects)
	p.pleasure.restore_tolerance(data.effects.get("tolerance",{}))
	p.pleasure.set_block_signals(false)
	p._last_stamina_limit = p.stamina_limit
	p.set_block_signals(true)
	p.sage_cooldowns.clear()
	_put(p,VITALS,data.values)
	if p.ignores_pleasure_interrupts(): p.clear_pleasure_interrupts()
	p.mana_stored = minf(p.mana_stored,p.mana_storage_capacity)
	p.miracle_time = minf(p.miracle_time,p.build.Skills.MIRACLE_SECONDS[body.miracle_rank])
	# Older saves started this timer while the effect was still active.
	if p.pleasure.calm_left > 0.0:
		p.spell_cooldowns.erase(p.Talents.CALM.id)
	p.invisible_left = minf(p.invisible_left, p.Talents.INVISIBLE.duration)
	p.set_block_signals(false)
	p.balance.set_block_signals(true)
	_put(p.balance,BALANCE,data.balance)
	p.balance.set_block_signals(false)
	_put(p.techniques,TECHNIQUES,data.cooldowns)
	if p.build.skills.has(&"firearms") and not p.techniques.gun_rank:
		p.techniques.rounds = 0
		p.techniques.reloading = false
		p.techniques.burst_index = 0
		p.techniques.reset_left = 0.0
	p.spell_rng.state = data.rng[0]
	p.pleasure.rng.state = data.rng[1]
	p.balance.rng.state = data.rng[2]
	# Refresh bound meters without replaying resource gains or losses.
	p.stamina_changed.emit()
	p.mana_changed.emit(0.0)
	p.mana_storage_changed.emit()
	p.pleasure.value_changed.emit(0.0)
	p.pleasure.changed.emit()
	p.gait_changed.emit()

static func _restore_hold(stage,book: Items,hold: Dictionary) -> void:
	var target
	if hold.has("supply"):
		target = stage.supplies
		if not hold.supply is Dictionary or not hold.get("_hold_slot") is int: return
		if not target.restore_contact(hold.supply, book, hold._hold_slot): return
	elif hold.has("box"):
		if hold.box < 0 or hold.box >= stage.containers.size() or hold.item <= 0 or hold.item >= book.pool.size(): return
		target = stage.containers[hold.box]
		if not target.loot.has(book.pool[hold.item]): return
	elif hold.has("door"):
		target = stage.openables[hold.door]
	else:
		# Older saves used -1 for a box that had no ground pickup index.
		if hold.pickup < 0: return
		target = stage.pickups[hold.pickup]
	var requires_press: bool = hold._nudging or stage.needs_hold(target,hold._hold_slot)
	if requires_press and hold._hold_source != &"" and not Input.is_action_pressed(hold._hold_source): return
	if hold.has("box"):
		target.selected_contact = hold.contact
		stage._chosen_loot = book.pool[hold.item]
	_put(stage,HOLD,hold)
	stage._hold_requires_press = requires_press
	stage.hold_target = target
	stage._hold_item = stage._interaction_item(target,stage._hold_slot)
	var cue = stage._interaction_cue(target,stage._hold_slot,stage._nudging)
	stage.hold_notice_changed.emit(stage._interaction_line(target,stage._hold_slot,cue,false))

static func _door_offset(door) -> float:
	return door.angle if door is Hinge else (door.progress if door is Track else door.slide)

static func _world(stage,book: Items) -> Dictionary:
	var w := {"boxes":[],"doors":[],"springs":[],"vents":[],"total":stage.total,
		"trap_rng":stage.traps.rng.state,"drop_rng":stage.drop_rng.state,
		"hypnosis_cells":stage.traps.hypnosis_cells,
		"traps":stage.traps.plates,"spent":stage.traps.spent,"rearm":stage.traps.rearm,"revealed":stage.traps.revealed,"previous":stage.traps._previous,"closing":[],"gates":{}}
	if stage.exit_circle.active:
		w.exit_circle = {"at":stage.exit_circle.position,"seconds":stage.exit_circle.elapsed}
	# Placement and finish derive from the layout seed, in stable hook order.
	w.hooks = []
	for i in stage.deployments.fixed_hooks: w.hooks.append(stage.player.hook_sources[i].remaining)
	stage.deployments.capture(w,book)
	w.lines = stage.lines.snapshot() if stage.lines else stage.line_memory
	w.arms = stage.arm_memory.duplicate(true)
	for arm in stage.capture_arms:
		w.arms[arm.position] = arm.snapshot()
	for door in stage.alarm_gates:
		w.gates[door.access_code] = stage.alarm_gates[door].capture()
	for box in stage.containers:
		w.boxes.append({"at":box.position,"kind":box.kind,"loot":book.list(box.loot),"searched":box.searched,"contents_seen":box.contents_seen,"opened_once":box.opened_once,
			"seen_loot":book.list(box.loot.filter(box.has_seen))})
	w.stools = stage.stools.filter(func(stool): return not stage.deployments.placed.has(stool)).map(func(stool): return stool.position)
	for door in stage.openables:
		var row := {"breached":door.breached,"lock":door.has_lock,"open":door.opened,"offset":_door_offset(door)}
		if door is ReaderDoor:
			row.reader = door.reader_state(stage.player)
		w.doors.append(row)
	for door in stage._pending_closures:
		w.closing.append(stage.openables.find(door))
	for spring in stage.mana_springs:
		if spring == stage.channel:
			w.channel = w.springs.size()
		w.springs.append([spring.rolled_position,spring.remaining])
	for vent in stage.ducts:
		w.vents.append(vent.hits)
	if Terms.rank("gate_verify"): w.archive_papers=book.list(stage.archive_papers)
	if not stage.vent_ready.is_empty(): w.vent_ready=stage.vent_ready.duplicate()
	return w

static func _restore_world(stage,book: Items,w: Dictionary) -> void:
	stage.deployments.restore(w,book)
	for i in w.get("hooks", []).size():
		var hook = stage.player.hook_sources[i]
		hook.remaining = w.hooks[i]
		hook.queue_redraw()
		if hook.remaining == 0.0: hook.broken.emit()
	for i in w.get("stools", []).size():
		stage.stools[i].relocate(w.stools[i])
	for i in w.boxes.size():
		var box = stage.containers[i]
		box.loot.assign(book.resolve(w.boxes[i].loot))
		box.searched = w.boxes[i].searched
		box.seen_loot.clear()
		var observed = w.boxes[i].get("seen_loot",[])
		if observed is Array:
			for item in box.loot:
				if w.boxes[i].get("contents_seen",false) or book.id(item) in observed:
					box.seen_loot[item] = true
		if not w.boxes[i].has("contents_seen"):
			preload("res://search_fixture.gd").order_by_grade(box.loot)
		box.queue_redraw()
	for i in w.doors.size():
		var door = stage.openables[i]
		var row: Dictionary = w.doors[i]
		door.has_lock = row.lock
		if door is ReaderDoor:
			door.restore_reader(row.reader,stage.player)
		if door.opened != row.open:
			# Restoring an open safe must not trigger a new alarm.
			door.set_block_signals(true)
			door.opened = row.open
			door.set_block_signals(false)
		if door is Hinge:
			var broken: bool = row.get("breached",false)
			if door.angle != row.offset or door.breached != broken:
				door.set_leaf_state(row.offset, broken)
			continue
		door.breached = row.get("breached",false)
		if _door_offset(door) == row.offset:
			continue
		if door is Track:
			door.progress = row.offset
			door.panel_moved.emit()
		else:
			door.slide = row.offset
			door._update_panel()
		door.queue_redraw()
	# Legacy surveys also set contents_seen without opening the door.
	stage.total = 0
	for i in w.boxes.size():
		var box = stage.containers[i]
		box.opened_once = w.boxes[i].get("opened_once",box.searched or box.door.opened)
		if box.opened_once: stage.total += 1
	for i in w.closing:
		stage._pending_closures.append(stage.openables[i])
	var channel: int = w.get("channel",-1)
	for i in w.springs.size():
		var spring = stage.mana_springs[i]
		if i == channel:
			stage.channel = spring
		spring.remaining = w.springs[i][1]
		spring.visible = spring.remaining > 0
		spring.set_process(spring.visible)
	stage.vent_ready.assign(w.get("vent_ready",{}))
	stage.archive_papers.assign(book.resolve(w.get("archive_papers",[])))
	for i in w.vents.size():
		stage.ducts[i].hits = w.vents[i]
		stage.ducts[i].queue_redraw()
	if w.has("exit_circle"): stage.exit_circle.restore(w.exit_circle.at,w.exit_circle.seconds)
	stage.traps.plates.assign(w.traps)
	stage.traps.restore_hypnosis(w)
	stage.traps.spent.assign(w.spent)
	stage.traps.rearm.assign(w.get("rearm",{}))
	stage.traps.revealed.assign(w.get("revealed",{}))
	stage.traps._previous.assign(w.previous)
	stage.traps.rng.state = w.get("trap_rng",stage.traps.rng.state)
	stage.drop_rng.state = w.get("drop_rng",stage.drop_rng.state)
	stage.traps.queue_redraw()
	stage.line_memory = w.get("lines",{})
	if stage.lines:
		stage.lines.restore(stage.line_memory)
	elif stage.line_memory.has("seals"):
		# The classic floor has no controller to release temporary locks.
		for index in stage.line_memory.seals:
			if stage.line_memory.seals[index].temporary:stage.openables[index].unlock()
		stage.line_memory=stage.line_memory.merged({"seals":{}},true)
	stage.arm_memory = w.get("arms",{})
	for arm in stage.capture_arms:
		arm.restore(stage.arm_memory.get(arm.position,{}))
	for door in stage.alarm_gates:
		stage.alarm_gates[door].restore(w.get("gates",{}).get(door.access_code,{}))

static func _shift(stage,book: Items) -> Dictionary:
	var e = stage.get_node("PatrolEncounter")
	var targets: Array = e.saved_enemies()
	var units := targets.filter(func(unit): return unit.kind != unit.Kind.TURRET)
	var data := {"alert":e.alert.value,"timers":_take(e,SHIFT),"rng":e.rng.state,
		"visitor":units.find(e._visitor),
		"dispatch":units.find(e._dispatch),"passages":{},"safes":[],"units":[],"turrets":[],"bolts":[],"capsules":[],
		"mount_indices":e.mount_indices.duplicate()}
	if e.iron_dock: data.iron_dock = e.iron_dock.global_position
	if not e.iron_mounts.is_empty():
		data.iron_sites = e.iron_mounts.map(func(mount): return mount.global_position)
	for mount in e.turrets:
		data.turrets.append(_take(mount, mount.SAVE_FIELDS))
	data.destroyed = e.destroyed
	data.field = e.field.snapshot(units)
	if e.iron_unit: data.iron_support = e.support.snapshot(units)
	data.security = _take(e.security,e.security.SAVE_FIELDS)
	data.loadout = _bindings(e._last_loadout,data)
	for door in e._passages:
		data.passages[stage.openables.find(door)] = e._passages[door]
	for box in e._opened_safes:
		data.safes.append(book.box_indices[box])
	for unit in units:
		var row := _take(unit,UNIT)
		if unit.iron:
			row.iron = _take(unit,unit.FIELDS)
			if unit.panel: row.iron.panel_index = stage.openables.find(unit.panel)
			if unit == stage.player.capture_arm: row.iron.grasp = unit.controls.snapshot()
		elif unit.peace > 0.0:
			row.peace = unit.peace
			row.recovery = unit.recovery
		row.special = _take(unit.special,unit.special.FIELDS)
		row.kind = unit.kind
		row.elite = unit.elite
		row.reserve = e._reserve.has(unit)
		row.former = e._former_combatants.has(unit)
		if unit in e._pending_defeat:
			row.pending = true
		row.route = unit.circuit
		row.cargo = book.list(unit.cargo)
		if unit.collecting():
			row.collecting = {"item":book.id(unit.pickup_target.item), "elapsed":unit.pickup_elapsed}
		data.units.append(row)
	for node in stage.get_children():
		if node is Bolt and node._impact_left == 0.0 and not node.is_queued_for_deletion():
			var shot := _take(node,FLIGHT)
			shot.target = targets.find(node.target) if is_instance_valid(node.target) else -1
			data.bolts.append(shot)
		elif node is CapsuleFlight and not node.landed and not node.is_queued_for_deletion():
			data.capsules.append({"start":node.global_position - node.travel,"at":node.global_position,"progress":node.progress})
	if e._carrier:
		var escort := {"carrier":units.find(e._carrier),"phase":e._stage,"trail":e._trail,
			"fitting":e._fitting_slots,"passages":[],"route":[]}
		for door in e._escort_passages:
			escort.passages.append(stage.openables.find(door))
		for step in e._route:
			var waypoint := {"at":step.at}
			if step.has("door"):
				waypoint.door = stage.openables.find(step.door)
			escort.route.append(waypoint)
		data.escort = escort
	if e.decoy:
		data.decoy = {"at":e.decoy.global_position,"left":e.decoy_left,"count":e._decoy_count,"locks":e._decoy_locks}
	return data

static func _restore_shift(stage, data: Dictionary, book: Items) -> void:
	var e = stage.get_node("PatrolEncounter")
	e.alert.value = data.alert
	e.destroyed = data.get("destroyed",0)
	stage.miracle.refresh()
	var mounts: Array = data.turrets
	for i in e.turrets.size():
		var mount = e.turrets[i]
		mount.apply_alert(e.alert.tier)
		if i < mounts.size():
			_put(mount, mount.SAVE_FIELDS, mounts[i])
			# Earlier deployments used the same health pool as fixed turrets.
			mount.health = mini(mount.health, mount.max_health)
			mount.restore_flight(mounts[i])
	_put(e.security,e.security.SAVE_FIELDS,data.get("security",{}))
	# Old saves counted objects. Rebuild both snapshots independently
	# of the actor's current equipment and any cached counts.
	data.timers._last_count = Body.inspection_total(data.loadout)
	_put(e,SHIFT,data.timers)
	var rope := _upper_rope(data)
	for slot in data.loadout:
		var item := _binding(data.loadout[slot],rope)
		item.is_chest_rope = Binding.is_chest_rope_at(slot,item.kind)
		e._last_loadout[slot] = item
		# Remove only locks discarded while restoring old mouthpieces. A real unlock may still be pending inspection.
		if slot == &"mouth" and data.loadout[slot].get("has_lock", false) and not item.has_lock:
			e._last_locks[slot] = false
	for i in data.safes:
		e._opened_safes[stage.containers[i]] = true
	for i in data.passages:
		e._passages[stage.openables[i]] = data.passages[i]
	if data.has("decoy"):
		e._place_decoy()
		e.decoy.global_position = data.decoy.at
		e.decoy_left = data.decoy.left
		e._decoy_locks.assign(data.decoy.locks)
		# The projection records every occupied slot, including unlocked ones.
		e._decoy_count = Body.inspection_total(e._decoy_locks)
		e.decoy.update_projection(e.decoy_left,stage.player.global_position)
	if stage.player.invisible_left > 0:
		stage.player.visibility_spell_changed.emit(true)
	for i in data.units.size():
		var row: Dictionary = data.units[i]
		var unit
		if i < e.patrols.get_child_count():
			unit = e.patrols.get_child(i)
			unit.apply_alert(e.alert.tier)
		else:
			unit = e._create_unit(row.kind,row.has("iron"))
		if row.get("elite",false): unit.make_elite(e.alert.tier)
		unit.assign_circuit(row.route,0)
		_put(unit,UNIT,row)
		if not unit.iron:
			unit.peace = row.get("peace",0.0)
			unit.recovery = row.get("recovery",0.0)
		if unit.kind == unit.Kind.BOX and not unit.iron:
			unit.health = mini(unit.health, unit.max_health)
		if row.has("iron"):
			_put(unit,unit.FIELDS,row.iron)
			unit.restore_ai()
			if row.iron.has("panel_index"): unit.panel = stage.openables[row.iron.panel_index]
			if row.iron.has("grasp"):
				stage.player.capture_arm = unit
				unit.controls.attach(unit,row.iron.grasp)
		if row.has("special"):
			_put(unit.special,unit.special.FIELDS,row.special)
			if unit.special.phase == unit.special.Phase.PULL: stage.player.tow_source = unit
		var hunts = e.hunt_routes.hunts
		if unit.hunt_route >= 0 and (unit.hunt_route >= hunts.size() or unit.hunt_stop < 0 or unit.hunt_stop >= hunts[unit.hunt_route].size()):
			unit.finish_hunt()
		if not row.has("reinforcement"):
			unit.reinforcement = not row.reserve and i >= e.Routes.BASE.size()
			if unit.health <= 0:
				e.security.disabled(unit)
				unit.bonus_claimed = true
		unit.cargo.assign(book.resolve(row.get("cargo",[])))
		if row.has("collecting"):
			for ground in stage.get_node("GroundItems").get_children():
				if ground.item == book.pool[row.collecting.item] and not ground.is_queued_for_deletion():
					unit.begin_pickup(ground,row.collecting.elapsed)
					break
		# A patrol could carry a seized blade in older saves.
		for index in range(unit.cargo.size()-1,-1,-1):
			if stage.player.dispel_magic_knife(unit.cargo[index]):
				unit.remove_cargo_at(index)
		if unit.mode == unit.Mode.LEGACY_COLLECT:
			unit.disengage()
		unit._sync_collision()
		unit.queue_redraw()
		if row.reserve:
			e._reserve.append(unit)
		if row.former:
			e._former_combatants.append(unit)
		if row.get("pending",false):
			e._pending_defeat.append(unit)
		if i == data.dispatch:
			e._dispatch = unit
		if i == data.visitor:
			e._visitor = unit
	e.field.restore(data.get("field",{}),e.units)
	if data.has("iron_support"): e.support.restore(data.iron_support,e.units)
	if data.has("escort"):
		# Arrival can already have committed the alert increase and confiscation.
		var escort: Dictionary = data.escort
		e.attach_carrier(e.patrols.get_child(escort.carrier))
		e._stage = escort.phase
		e._trail = escort.trail
		e._fitting_slots.assign(escort.fitting)
		e.alert.order_chest_rope(stage.player.body,e._fitting_slots)
		for i in escort.passages:
			e._escort_passages.append(stage.openables[i])
		for step in escort.route:
			var waypoint := {"at":step.at}
			if step.has("door"):
				waypoint.door = stage.openables[step.door]
			e._route.append(waypoint)
		if e._carrier.iron: e.restore_iron_escort(data.units[escort.carrier].position)
		e.queue_redraw()
	for shot in data.get("capsules",[]):
		stage._launch_capsule(shot.start, shot.at, shot.progress)
	for shot in data.get("bolts",[]):
		var bolt := Bolt.new()
		stage.add_child(bolt)
		_put(bolt,FLIGHT,shot)
		if shot.target >= 0:
			bolt.target = e.enemies[shot.target]
		bolt.resume_flight(stage.player,stage.get_node("Sight"))
	e.rng.state = data.rng
	if not data.has("security"): e._update_roster()
	e.alert_changed.emit()
