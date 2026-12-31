extends RefCounted

const Alert := preload("res://factory/alert_rules.gd")
const Body := Alert.Body
const Binding := Body.Binding
const Patrol := preload("res://factory/patrol.gd")
const COST := {"take":1, "lock":1, "tighten":1, "raise":1, "add":2, "accessory":2, "upgrade":3, "wrap":5}
const MAINTENANCE := ["lock", "tighten", "raise", "upgrade"]
const VERB := {"lock":"锁上%s", "tighten":"收紧%s", "raise":"调高%s", "upgrade":"加固%s"}

# Commit exactly one affordable change. The encounter owns time, stock and the visit record.
static func perform(encounter, unit, points: int, remaining: int, done: Dictionary, behavior: String) -> Dictionary:
	if remaining <= 0: return {}
	var actor = encounter.actor
	var body: Body = actor.body
	var drone: bool = unit.kind == Patrol.Kind.DRONE
	if not drone and not done.has("take"):
		var item = encounter.get_parent().confiscate_one(unit)
		if item:
			done["take"] = true
			return {"cost":COST.take, "label":String(TranslationServer.translate("没收%s")) % item.inventory_label()}
	if body.miracle_rank >= 2: return {}
	var alert := Alert.new()
	alert.value = points
	var slots := body.inspection_locks().keys()
	var preferred := _targets(behavior)
	var bound: bool = body.trait_of("arm_bound") == 3 and body.trait_of("leg_bound") == 3
	if behavior.begins_with("struggle:"):
		var target := StringName(behavior.trim_prefix("struggle:"))
		if target in slots:
			var focused := _maintain(actor, target, "tighten", done, alert.uniform_grade)
			if focused: return focused
	if not preferred.is_empty():
		slots = slots.filter(func(s): return s in preferred) + slots.filter(func(s): return s not in preferred)
	var actions: Array
	if bound:
		actions = MAINTENANCE + ["wrap", "accessory"]
	elif drone:
		actions = ["raise","accessory","add","lock","tighten"] if behavior == "rest" else ["add","raise","accessory","lock","tighten"]
	else:
		actions = ["lock","tighten","upgrade","wrap","add","accessory","raise"]
	for action: String in actions:
		if COST[action] > remaining: continue
		if action in MAINTENANCE:
			if drone and action == "upgrade": continue
			for slot: StringName in slots:
				var result := _maintain(actor,slot,action,done,alert.uniform_grade)
				if result: return result
			continue
		if done.has(action) or (drone and unit.stock <= 0): continue
		var point: StringName
		if action == "wrap":
			if drone: continue
			point = _wrap(body,alert)
		else:
			point = alert.field_add(body,encounter.rng,drone,preferred,action == "accessory",done)
		if point:
			done["add:" + str(point) if action == "add" else action] = true
			return {"cost":COST[action], "label":_label(body,point,"追加%s"), "consumes_stock":drone}
	return {}

static func _targets(behavior: String) -> Array:
	match behavior:
		"spell": return [&"mouth", Binding.MUZZLE]
		"tool": return [&"wrist", Body.Upper.WRIST_SLOT, &"palm", &"fingers"] + Binding.TAPE_SLOTS
		"escape", "travel": return Body.LIMBS[1]
	if behavior.begins_with("struggle:"):
		var slot := StringName(behavior.trim_prefix("struggle:"))
		if slot in Body.ARM_COVERAGE: return Body.ARM_COVERAGE
		if slot in Body.LIMBS[1]: return Body.LIMBS[1]
		return [slot]
	return []

static func _maintain(actor, slot: StringName, action: String, done: Dictionary, ceiling: int) -> Dictionary:
	var key := action + ":" + str(slot)
	if done.has(key) or (action == "raise" and done.has("raise")): return {}
	var body: Body = actor.body
	var item := body.binding_at(slot)
	if not item: return {}
	match action:
		"lock":
			if item.zipper_open or body.blocked_by_chastity(slot) or not body.add_lock(slot): return {}
		"tighten":
			if not body.retighten_site(slot): return {}
		"raise":
			if not actor.raise_field_motor(slot): return {}
			done["raise"] = true
		"upgrade":
			if not body.upgrade_site(slot,ceiling): return {}
	done[key] = true
	return {"cost":COST[action], "label":_label(body,slot,VERB[action])}

static func _label(body: Body, slot: StringName, verb: String) -> String:
	var site: String = body.slot_names.get(slot,"")
	var item := body.binding_at(slot)
	var label: String = String(TranslationServer.translate(verb)) % TranslationServer.translate(item.display_name)
	if site and not site in item.display_name and not item.trait_of("accessory"):
		return String(TranslationServer.translate(site)) + " · " + label
	return label

static func _wrap(body: Body, alert: Alert) -> StringName:
	if alert.sleeve_kind == -1 or body.is_worn(Binding.SUIT_FRONT) or body.wearing_jacket(): return &""
	var slot := &"armbinder"
	var kind := alert.sleeve_kind
	var sleeve := body.binding_at(slot)
	# Only add compatible outer layers. Prayer sleeves and jackets strip existing pieces.
	if sleeve:
		if alert.value < 100 or not sleeve.trait_of("sleeve") >= 2 or not body.can_wear_suit(): return &""
		slot = Binding.SUIT_FRONT
		kind = Binding.Kind.LATEX_SUIT
	elif not body.can_wear_armbinder(): return &""
	body.equip_binding(slot,kind,false,true,false,true,alert.fit,alert.tier)
	return slot if body.is_worn(slot) else &""
