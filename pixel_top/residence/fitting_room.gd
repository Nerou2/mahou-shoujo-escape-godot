extends RefCounted

const State := preload("res://factory/run_state.gd")
const Collection := preload("res://player/gear_collection.gd")
const Body := preload("res://player/body_parts.gd")
const B := Body.Binding
const Upper := Body.Upper
const Options := preload("res://factory/display_options.gd")

var model := Body.new()
var plan: Array[Dictionary] = []
var choices := {}
var original := {}
var source: Body

func _init(body: Body, patterns: Array) -> void:
	source = body
	original = _snapshot()
	model.at_home = true
	_reset()
	for entry in patterns:
		var item := Collection.make(entry)
		if item.trait_of("k9") and not Options.k9_enabled: continue
		if item.kind==B.Kind.SHOCK_COLLAR and not Options.shock_collar_enabled: continue
		for point in _points(entry,item):
			if not choices.has(point): choices[point] = []
			choices[point].append(entry)

func _notification(what: int) -> void:
	if what==NOTIFICATION_PREDELETE: model.free()

func _snapshot() -> Dictionary:
	var data := {}
	data.wear = State._bindings(source._worn,data,source.active_gear)
	return data

func _reset() -> void:
	model.primary_family = source.primary_family
	model.miracle_rank = source.miracle_rank
	State.restore_wear(model,original)
	model.settle_equipment()

static func _points(entry: Dictionary, item: B) -> Array:
	if item.trait_of("egg_slot"):
		return [B.BEADS] if item.trait_of("k9") else B.EGG_SITES.keys()
	if item.trait_of("plain_tie") and not item.is_chest_rope:
		var sites := []
		for limb in Body.LIMBS:
			for slot in limb:
				if B.kind_for(slot,item.family)==item.kind: sites.append(slot)
		if B.kind_for(&"nipples",item.family)==item.kind and not B.is_chest_rope_at(&"nipples",item.kind):
			sites.append(&"nipples")
		return sites
	return [entry.slot]

static func _site(body: Body, point: StringName, item: B) -> StringName:
	if point==&"nipples" and not item.trait_of("nipple_ring"): return body.chest_belt_slot()
	return point

static func reason(body: Body, point: StringName, entry: Dictionary) -> String:
	if body.miracle_rank: return "变身中"
	var item := Collection.make(entry)
	var site := _site(body,point,item)
	if body.covered_by_suit(site): return "拘束衣遮挡"
	if body.blocked_by_chastity(site): return "贞操带遮挡"
	if body.fitting_blocked(site): return "外层遮挡"
	if item.trait_of("egg_slot"):
		if body.inner_cover(): return "外层遮挡"
		if body.egg_slots().size()>=B.EGG_SLOTS.size(): return "已满"
		if item.trait_of("k9"):
			item.egg_site = point
			for pocket in B.EGG_SLOTS:
				if not body.is_worn(pocket) and Body.K9.accepts(body,pocket,item,false): return ""
			return "已占用"
		return ""
	if body.is_worn(site): return "已占用"
	if item.gear and item.gear.covered.any(body.is_worn): return "已占用"
	if item.upper_rope:
		if body.upper_rope or body.is_worn(B.JACKET_WRIST) or not body.can_equip_upper_rope(entry.back): return "手臂受限"
	if site==&"wrist" and body.is_worn(Upper.WRIST_SLOT) and item.kind!=B.Kind.HANDCUFFS: return "已占用"
	if item.is_chest_rope and not body.can_equip_chest_rope(): return "需要上身绳缚"
	if site==B.MUZZLE:
		if not body.has_harness_gag(): return "需要马具口球"
		if body.binding_at(&"mouth").level!=item.level: return "口球等级不符"
	if site==B.WAND and not body.is_worn(&"thigh_root"): return "需要腿环或腿带"
	if item.kind==B.Kind.ANAL_HOOK and not body.has_hook_anchor(): return "需要项圈或腕绳"
	if item.trait_of("tape") and not body.can_equip_tape(item.kind): return "手部受限"
	if site==&"sole" and body.is_worn(&"footwear"): return "鞋履遮挡"
	if site==&"footwear" and (body.is_worn(&"toes") or body.is_worn(&"sole")): return "足部受限"
	if site==B.SUIT_FRONT and not body.can_wear_suit(): return "姿势不符"
	if site==B.JACKET_WRIST and not item.trait_of("k9"):
		if body.is_worn(B.JACKET_UPPER): return "加固带未解"
		if item.kind==B.Kind.PRAYER_BAG and not body.upper_rope: return "需要后手观音缚"
		if item.trait_of("jacket") or item.kind==B.Kind.PRAYER_ARMBINDER:
			if body.upper_rope or Body.ARM_COVERAGE.any(body.is_worn): return "手臂受限"
		elif not body.can_wear_armbinder(item.kind): return "姿势不符"
	if item.trait_of("k9") and not Body.K9.accepts(body,site,item,false): return "部位冲突"
	return ""

static func _wear(body: Body, point: StringName, entry: Dictionary, mode: int) -> bool:
	# Only the newly made device starts full. Existing gear and the collection are untouched.
	var item := Collection.make(entry)
	var device: Variant = item.motor if item.motor else item.shock
	if mode != -1 and (not device or mode not in B.Motor.Mode.values()): return false
	var site := _site(body,point,item)
	if item.upper_rope:
		return body.equip_upper_rope(entry.front,entry.back,entry.level)
	if item.trait_of("egg_slot"):
		item.egg_site = point
		for pocket in B.EGG_SLOTS:
			if not body.is_worn(pocket):
				site = pocket
				break
	elif item.trait_of("tape") or item.trait_of("sleeve") or item.kind==B.Kind.JACKET:
		body.equip_binding(site,item.kind,false,false,entry.level==3,entry.level==4,1.0)
		var worn := body.binding_at(site)
		return worn!=null and worn.kind==item.kind
	elif item.trait_of("pull_out"):
		return body.equip_beads(entry.level,false,item.kind)
	if device:
		if mode < 0: device.configure(clampi(item.level-1,0,3))
		else: device.switch_mode(mode)
	return body.commit_binding(site,item)

func try_on(point: StringName, entry: Dictionary, mode := -1) -> bool:
	if entry not in choices.get(point,[]) or not reason(model,point,entry).is_empty(): return false
	var change := {"point":point,"entry":entry,"mode":mode}
	if not _apply(model,change): return false
	plan.append(change)
	return true

func lock(point: StringName) -> bool:
	if model.miracle_rank or not model.add_lock(point): return false
	plan.append({"point":point})
	return true

static func _apply(body: Body, change: Dictionary) -> bool:
	if not change.has("entry"): return body.add_lock(change.point)
	return _wear(body,change.point,change.entry,change.mode)

func undo(all := false) -> void:
	if all: plan.clear()
	else: plan.pop_back()
	_reset()
	for change in plan: _apply(model,change)

func confirm() -> bool:
	if plan.is_empty() or not source.at_home or source.miracle_rank or original!=_snapshot(): return false
	# The home simulation is paused. Replay the exact order tested on the detached model.
	for change in plan:
		if not _apply(source,change): return false
	plan.clear()
	return true
