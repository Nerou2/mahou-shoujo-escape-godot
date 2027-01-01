extends Node

const K9 = preload("res://mods/k9/actions.gd")

const Terms := preload("res://factory/terms.gd")

const BuildMode := preload("res://factory/build_mode.gd")

const Contact := preload("res://player/body_contact.gd")
const Binding := preload("res://player/restraint.gd")
const Upper := Binding.Upper
const Balance := preload("res://player/balance_struggle.gd")
const Slip := preload("res://player/slip_practice.gd")
static var belt_preset := preload("res://player/belt_preset.gd").new()
var primary_family := Binding.Family.LEATHER
var at_home := false

# Each point has an ID, a label and optionally a list of more precise points.
const REGIONS := [
	{"name": "头颈", "groups": [
		{"name": "", "parts": [[&"eyes", "眼部"], [&"mouth", "口部"], [Binding.PLUG_CORE, "内件"], [Binding.MUZZLE, "口套"], [&"neck", "颈部"]]},
	]},
	{"name": "手胸", "groups": [
		{"name": "手臂", "parts": [
			[&"shoulder_left", "左肩"], [&"shoulder_right", "右肩"], [&"armbinder", "单手套"],
			[&"upper_arm", "大臂", [[&"mid_upper_arm", "大臂上侧"], [&"above_elbow", "手肘上方"]]],
			[&"forearm", "小臂", [[&"below_elbow", "手肘下方"], [&"mid_forearm", "小臂中间"]]],
			[&"hand", "手部", [[&"wrist", "手腕"], [Upper.WRIST_SLOT, "腕绳"], [&"palm", "手掌"], [&"fingers", "手指"]]],
			[&"hand", "胶带", [[Binding.TAPE_HANDS[0], "左手"], [Binding.TAPE_HANDS[1], "右手"], [Binding.TAPE_OUTER, "双手"]]],
		]},
		{"name": "", "parts": [[&"suit", "全身"]]},
		{"name": "加固带", "parts": [[&"armbinder_upper_band", "大臂加固带"], [&"armbinder_wrist_band", "手腕加固带"]]},
	]},
	{"name": "臀腿", "groups": [
		{"name": "双腿", "parts": [
			[&"thigh", "大腿", [[&"thigh_root", "大腿根"], [&"mid_thigh", "大腿中部"], [&"above_knee", "膝盖上方"]]],
			[&"calf", "小腿", [[&"below_knee", "膝盖下方"], [&"mid_calf", "小腿中间"]]],
		]},
		{"name": "足部", "parts": [[&"ankle", "脚踝"], [&"sole", "脚掌"], [&"toes", "脚趾"], [&"footwear", "鞋履"]]},
	]},
	{"name": "敏感部位", "show_heading": false, "columns": 2, "groups": [
		{"name": "", "parts": [[&"nipples", "乳头"], [&"nipples_outer", "乳头外侧"]]},
		{"name": "", "parts": [[&"anus", "后庭"], [&"anus_inner","后庭内"]]},
		{"name": "", "parts": [[&"vagina", "", [[&"vagina_outer", "小穴外"], [&"vagina_inner", "小穴内"]]]]},
		{"name": "", "parts": [[Binding.CHASTITY, "贞操带·前"], [Binding.CHASTITY_BACK, "贞操带·后"]]},
		{"name": "震动", "parts": [[&"egg_1","1"], [&"egg_2","2"], [&"egg_3","3"], [Binding.WAND,"震动棒"]]},
	]},
]

signal equipment_changed
signal binding_equipped(item: Binding)
signal bead_pulses(count: int, gain: float)
signal bell_rang(power: int)
signal slip_motion
signal struggle_tension(item: Binding, continuing: bool)
# Partial pulls are local foley only. The struggle signal also alerts nearby enemies via bells.
signal pull_tension(item: Binding)
signal binding_notice(point: StringName, item: Binding, event: StringName)
signal tamper_broken
# Structural changes already refresh durability through equipment_changed.
signal durability_changed
signal sensitivity_changed

const LIMBS := [
	[&"mid_upper_arm", &"above_elbow", &"below_elbow", &"mid_forearm", &"wrist", &"palm", &"fingers"],
	[&"thigh_root", &"mid_thigh", &"above_knee", &"below_knee", &"mid_calf", &"ankle", &"sole", &"toes"],
]
const ARM_COVERAGE := LIMBS[0] + Binding.TAPE_SLOTS + [Upper.WRIST_SLOT]
const BAND_SITES := {&"armbinder_upper_band": &"mid_upper_arm", &"armbinder_wrist_band": &"wrist"}
const SHOULDERS := Upper.SHOULDERS
const Status := preload("res://player/status_effect.gd")
const FOOT_POINTS := [&"ankle", &"sole", &"toes"]
const ForefootEffects := {&"sole":Status.Id.SOLE,&"toes":Status.Id.TOES}

var nipple_rings: bool:
	get:
		var item := binding_at(&"nipples")
		return item != null and item.trait_of("nipple_ring") > 0
	set(worn):
		if covered_by_suit(&"nipples"): return
		if (worn and motor) or (not worn and not nipple_rings): return
		if worn: equip_binding(&"nipples", Binding.Kind.VIBRATION_RING)
		else: remove_binding(&"nipples")

var motor: Binding.Motor:
	get:
		var item := binding_at(&"nipples")
		return item.motor if item else null

# One action emits one noise at the loudest equipped bell's level.
func loudest_bell() -> Binding:
	if miracle_rank: return null
	var ring := bell_ring()
	var neck := binding_at(&"neck")
	if neck and neck.kind == Binding.Kind.BELL_COLLAR and (not ring or neck.level > ring.level):
		return neck
	return ring

func bell_ring() -> Binding:
	var ring := binding_at(&"nipples")
	return ring if ring and ring.kind == Binding.Kind.BELL_RING else null

func can_fit_ring(kind: Binding.Kind) -> bool:
	return not covered_by_suit(&"nipples") and (not nipple_rings or Binding.Traits.of(kind, "nipple_ring") > binding_at(&"nipples").trait_of("nipple_ring"))

func _sensitivity_bonus(site: StringName) -> float:
	var rate := 0.05 if _sensitivity_site(site) == &"vagina" else 0.025
	return rate * sensitivity(site)

func vibration_gain(base: float, site := &"nipples") -> float:
	if site == Binding.INSERT and is_worn(site):
		return base * (1.0 + sensitivity(site) * binding_at(site).trait_of("pulse_sensitivity") * 0.01)
	if site == Binding.WAND and is_worn(Binding.CHASTITY): base *= 0.5
	return base * (1.0 + _sensitivity_bonus(site))

func blocked_by_chastity(point: StringName) -> bool:
	return is_worn(Binding.CHASTITY) and (point in Binding.CrotchGear.covered or point in Binding.EGG_SITES or point in Binding.EGG_SLOTS or point == Binding.WAND)

func inner_cover() -> Binding:
	return binding_at(Binding.CHASTITY) if is_worn(Binding.CHASTITY) else binding_at(&"vagina_outer")

func egg_slots(site := &"") -> Array[StringName]:
	var slots: Array[StringName] = []
	for point in Binding.EGG_SLOTS:
		var item := binding_at(point)
		if item and (site == &"" or item.egg_site == site):
			slots.append(point)
	return slots

# Slot identity stays fixed when another unit is removed. The belt owns the outer sites.
func equip_egg(site: StringName, alert_tier := -1, controlled := false) -> StringName:
	if not controlled and blocked_by_chastity(site): return &""
	if covered_by_suit(site) or not Binding.EGG_SITES.has(site): return &""
	for point: StringName in Binding.EGG_SLOTS:
		if not is_worn(point):
			var item := Binding.new(Binding.Kind.VIBRATION_EGG, maxi(2,alert_tier+1))
			item.egg_site = site
			item.motor.configure(motor_tier(alert_tier))
			return point if commit_binding(point,item) else &""
	return &""

func hook_anchor(slot: StringName, item: Binding) -> bool:
	if not item: return false
	if slot == &"neck": return item.family == Binding.Family.COLLAR
	return slot in [&"wrist", Upper.WRIST_SLOT] and item.family == Binding.Family.ROPE

func has_hook_anchor() -> bool:
	for slot in [&"neck", &"wrist", Upper.WRIST_SLOT]:
		if hook_anchor(slot, binding_at(slot)): return true
	return false

func _anchor_damage(slot: StringName, item: Binding, loss: float) -> void:
	if loss <= 0.0 or not hook_anchor(slot,item): return
	var hook := binding_at(Binding.BEADS)
	if hook and hook.kind == Binding.Kind.ANAL_HOOK:
		bead_pulses.emit(0, _pulse_damage(hook))

func equip_beads(level := 3, controlled := false, kind := Binding.Kind.BEADS) -> bool:
	if not Binding.Traits.of(kind, "pull_out") or (kind == Binding.Kind.ANAL_HOOK and not has_hook_anchor()): return false
	if not controlled and blocked_by_chastity(Binding.BEADS): return false
	if level not in Binding.BEAD_SIZES: return false
	if covered_by_suit(Binding.BEADS) or is_worn(Binding.BEADS): return false
	var item := Binding.new(kind,level)
	if not commit_binding(Binding.BEADS,item): return false
	_bead_feedback(item,item.bead_count())
	return true

func beads_accessible() -> bool:
	return is_worn(Binding.BEADS) and not covered_for_tools(Binding.BEADS)

func _bead_feedback(item: Binding, count: int, tension := 0.0) -> void:
	if count > 0 or tension > 0.0:
		var weight := 5 if item.kind == Binding.Kind.ANAL_HOOK and item.durability <= 0.0 else 1
		bead_pulses.emit(count, weight * count * (Binding.BEAD_SIZES[item.level].gain + sensitivity(&"anus")) + tension)

func remember_bead_hook(item: Binding, tip: Vector2, origin: Vector2) -> void:
	if binding_at(Binding.BEADS) == item and item.trait_of("pull_ring"):
		item.bead_return = Vector3(tip.x,tip.y,origin.distance_to(tip))

func refill_beads() -> void:
	var item := effective_binding_at(Binding.BEADS)
	if not item: return
	item.bead_return = Binding.NO_BEAD_RETURN
	if item.durability >= 100.0: return
	var missing := 0 if item.kind == Binding.Kind.ANAL_HOOK else 10 - item.bead_count()
	item.durability = 100.0
	settle_equipment(false)
	_bead_feedback(item,missing)

func pull_beads(damage: float, manual := false) -> bool:
	if not beads_accessible() or damage < 0.0: return false
	var item := binding_at(Binding.BEADS)
	var before := item.bead_count()
	var extra := _pulse_damage(item) if manual else 0.0
	item.durability = maxf(0.0, item.durability - damage)
	var crossed := before - item.bead_count()
	if manual and damage > 0.0 and crossed == 0:
		pull_tension.emit(item)
	if item.durability <= 0.0:
		remove_binding(Binding.BEADS, &"detached")
	else:
		settle_equipment(false)
	_bead_feedback(item,crossed,extra)
	return true

func equip_insert(alert_tier := -1, controlled := false, kind: int = Binding.Kind.INSERT_WAND) -> bool:
	if not Binding.Traits.of(kind, "insert_pulse"): return false
	if not controlled and blocked_by_chastity(Binding.INSERT): return false
	if is_worn(Binding.INSERT) or covered_by_suit(Binding.INSERT): return false
	var device := Binding.new(kind)
	device.motor.configure(motor_tier(alert_tier))
	return commit_binding(Binding.INSERT,device)

func equip_wand(alert_tier := -1, level := 0, controlled := false) -> bool:
	if miracle_rank >= 2: return false
	if not controlled and blocked_by_chastity(Binding.WAND): return false
	if is_worn(Binding.WAND) or covered_for_tools(&"thigh_root"): return false
	var tier := motor_tier(alert_tier)
	var device := Binding.new(Binding.Kind.WAND,clampi(level if level else tier+1,3,4))
	device.motor.configure(tier)
	if not is_worn(&"thigh_root") and not wear_garter(tier): return false
	return commit_binding(Binding.WAND,device)

# A return trip also covers devices hidden by a transformation. Leave their batteries intact.
func start_home_motors() -> void:
	for item: Binding in _worn.values():
		if item.motor: item.motor.switch_on()

func motor_tier(tier: int) -> int:
	if tier >= 0: return tier
	var patrol := get_node_or_null("../../PatrolEncounter") if is_inside_tree() else null
	return patrol.alert.tier if patrol else 0

func egg_blocked(slot: StringName) -> bool:
	return slot in Binding.EGG_SLOTS and inner_cover() != null

func decay_factor() -> float:
	return maxf(0.0,1.0 - 0.1 * sensitivity(&"nipples")) if not miracle_rank and nipple_rings else 1.0

func chest_belt_slot() -> StringName:
	return &"nipples_outer" if nipple_rings else &"nipples"

func can_equip_chest_rope() -> bool:
	return not is_worn(Binding.SUIT_FRONT) and Binding.chest_rope_supported(_worn)

var _slot_parents: Dictionary[StringName, StringName] = {}
var slot_names: Dictionary[StringName, String] = {}
var _worn: Dictionary[StringName, Binding] = {}
var _broken_tag := false
var _last_slip: Binding
var _slip_start := 0.0
var active_gear: Dictionary[Binding, Binding.SensitiveEquipment] = {}
var _timed_gear: Dictionary[Binding, Binding.SensitiveEquipment] = {}
var _rope_sites: Dictionary[StringName, Binding] = {}
var _has_wet_ropes := false
const Talents := preload("res://player/talent_build.gd")
const THIGH_SITES := [&"thigh_root", &"mid_thigh", &"above_knee"]

func wears_garter() -> bool:
	var root := binding_at(&"thigh_root")
	return root != null and root.kind == Binding.Kind.GARTER

func thigh_storage_site() -> StringName:
	if miracle_rank: return &"thigh_root" if wears_garter() else &""
	for site in THIGH_SITES:
		if is_worn(site) and not covered_for_tools(site): return site
	return &""

func can_wear_garter() -> bool:
	# A hidden binding still owns its slot when the transformation ends.
	return not is_worn(&"thigh_root") and (miracle_rank > 0 or not covered_for_tools(&"thigh_root"))

func wear_garter(alert_tier := -1) -> bool:
	if not can_wear_garter(): return false
	return commit_binding(&"thigh_root", Binding.new(Binding.Kind.GARTER,clampi(motor_tier(alert_tier)+1,2,4)))

func set_thigh_load(count: int) -> void:
	var root := binding_at(&"thigh_root")
	if not root or root.kind == Binding.Kind.GARTER or root.storage_gains.size() == count: return
	root.set_storage_load(count)
	if root.durability <= 0.0 or (root.trait_of("slip_track") > 0 and root.slip_durability <= 0.0):
		remove_binding(&"thigh_root")
	else:
		settle_equipment(false)

const LOCAL_BELT_SITES := [&"thigh_root", &"sole", &"toes"]
var toe_rank := 0
var slip_head_start: Callable
var _outfit_fit_scale := 1.0
var can_cast_with_toes: bool:
	get: return toe_rank >= 3 and not is_worn(&"toes") and not wearing_heels and not covered_by_suit(&"toes")

func hand_point(point: StringName) -> bool:
	return _slot_parents.get(point,&"") == &"hand"

var _sensitivity: Dictionary[StringName, int] = {}

func _sensitivity_site(point: StringName) -> StringName:
	if point in [Binding.WAND, Binding.CHASTITY]: point = &"vagina_outer"
	if point == Binding.CHASTITY_BACK: point = &"anus"
	if point in Binding.EGG_SLOTS and is_worn(point):
		point = binding_at(point).egg_site
	if point == &"anus_inner": return &"anus"
	if point == &"nipples_outer": return &"nipples"
	return &"vagina" if point in [&"vagina_outer", &"vagina_inner"] else point

func has_sensitivity(point: StringName) -> bool:
	return (point == &"toes" and toe_rank > 0) or Talents.SENSITIVE_SITES.has(_sensitivity_site(point))

func sensitivity(point: StringName) -> int:
	return _sensitivity.get(_sensitivity_site(point), 0)

func set_sensitivity(point: StringName, value: int) -> void:
	var site := _sensitivity_site(point)
	var next_value := clampi(value, 0, Talents.SENSITIVITY_CAP)
	if not has_sensitivity(site) or sensitivity(site) == next_value:
		return
	_sensitivity[site] = next_value
	if site in LOCAL_BELT_SITES and is_worn(site):
		_sync_local_belt(site, binding_at(site))
	sensitivity_changed.emit()

# Trigger type is fixed while equipped. Only timed and combined effects tick at rest.
func _set_active_gear(item: Binding, gear: Binding.SensitiveEquipment) -> void:
	_timed_gear.erase(item)
	if not gear:
		active_gear.erase(item)
		return
	active_gear[item] = gear
	if gear.trigger != Binding.SensitiveEquipment.Trigger.PASSIVE:
		_timed_gear[item] = gear

func _sync_local_belt(site: StringName, item: Binding) -> void:
	if item.kind == Binding.Kind.GARTER: return
	if sensitivity(site) == 0:
		_set_active_gear(item, null)
	elif not active_gear.has(item):
		var effect: Binding.SensitiveEquipment = Binding.Traits.row(Binding.Kind.CROTCH_BELT).gear.duplicate()
		effect.covered = [site]
		effect.stimulated = [site]
		effect.base_pleasure = effect.LOCAL_BASE
		_set_active_gear(item, effect)

func wears_tight_contact_belt() -> bool:
	if miracle_rank: return false
	var belt := binding_at(&"vagina_outer")
	if belt and belt.trait_of("crotch") > 0 and belt.state() == Binding.State.TIGHT:
		return true
	for site: StringName in LOCAL_BELT_SITES:
		var item := binding_at(site)
		if item and active_gear.has(item) and item.state() == Binding.State.TIGHT:
			return true
	return false

func vibration_pull(item: Binding, band: int) -> float:
	if not item.trait_of("insert_pulse"): return 0.0
	return _pulse_damage(item) * Binding.INSERT_PULL[band]

func _pulse_damage(item: Binding) -> float:
	var gear := active_gear[item]
	if item.trait_of("insert_pulse") > 0:
		return gear.base_pleasure * (1.0 + sensitivity(Binding.INSERT) * item.trait_of("pull_sensitivity") * 0.01)
	var multiplier: float = Binding.SensitiveEquipment.STATE_MULTIPLIERS[item.state()]
	if gear.has_tension:
		var scale := 1.0
		for point in gear.stimulated:
			scale += _sensitivity_bonus(point)
		if item.kind == Binding.Kind.ANAL_HOOK: return gear.base_pleasure * scale
		if item.kind == Binding.Kind.BEADS: return gear.base_pleasure * scale * item.bead_count() / 10.0
		# Rings have no adjustable tightness.
		return gear.base_pleasure * scale * (1.0 if (item.trait_of("nipple_ring") > 0 and item.trait_of("motor") == 0) else multiplier)
	var amount := gear.base_pleasure
	for point in gear.stimulated:
		amount += sensitivity(point) * gear.TIMED_SENSITIVITY_FACTORS.get(point, 1.0)
	return amount * multiplier

func _moving_sole() -> Binding:
	if miracle_rank or wearing_heels:
		return null
	var sole := binding_at(&"sole")
	return sole if sole and active_gear.has(sole) else null

func landing_stimulus() -> float:
	# Landing is independent of the equipment's stamina counter.
	var sole := _moving_sole()
	return _pulse_damage(sole) if sole else 0.0

func stimulate(seconds: float, stamina_cost: float, receive: Callable, ground_move := false, posture_or_hop := false) -> void:
	if miracle_rank: return
	var sole := _moving_sole() if ground_move else null
	var sources := active_gear if stamina_cost > 0.0 else _timed_gear
	for item in sources:
		var n := sources[item].pulses(seconds, stamina_cost)
		if n > 0:
			var damage := _pulse_damage(item)
			if item == sole or (item.kind == Binding.Kind.ANAL_HOOK and (ground_move or posture_or_hop)):
				damage *= 2.0
			for pulse in n:
				receive.call(damage)

func fall_stimulus() -> float:
	if miracle_rank: return 0.0
	var total := 0.0
	for item in active_gear:
		var gear := active_gear[item]
		if gear.trigger != Binding.SensitiveEquipment.Trigger.TIMED:
			total += _pulse_damage(item)
	return total

func has_wet_ropes() -> bool:
	return _has_wet_ropes

func update_wet_ropes(delta: float, touches_water: Callable) -> void:
	var near_water := not miracle_rank and touches_water.is_valid()
	if _rope_sites.is_empty() or (not near_water and not _has_wet_ropes): return
	var changed := false
	_has_wet_ropes = false
	for point in _rope_sites:
		var item := _rope_sites[point]
		var was_wet := item.wet_left > 0.0
		if near_water and not covered_for_tools(point) and not blocked_by_chastity(point) and touches_water.call(point):
			item.wet_left = Binding.WET_SECONDS
		elif was_wet:
			item.wet_left -= delta
			if item.wet_left <= 0.000001: item.wet_left = 0.0
		var wet := item.wet_left > 0.0
		_has_wet_ropes = _has_wet_ropes or wet
		changed = changed or was_wet != wet
	if changed: settle_equipment(false)

var collar_charm: Binding.Charm:
	get:
		var neck := effective_binding_at(&"neck")
		return neck.charm if neck else Binding.Charm.NONE

func tighten_collar() -> void:
	var neck := binding_at(&"neck")
	if not neck: return
	var cap := minf(neck.max_durability, neck.initial_for(Binding.Method.STRUGGLE) * Binding.FITTED_RATIO)
	if neck.durability < cap:
		neck.durability = minf(cap, neck.durability + 5.0)
		settle_equipment(false)

var miracle_rank := 0
# 全身谓词里整套重算时存下的几个。只有 _recompute_equipment() 写，别处一律问 trait_of()。
var _blinded := 0
var _arm_bound := 0
var _leg_bound := 0
var _hands_bound := false
var _feet_bound := false
var _ankles_together := false
var stamina_cost_factor: float:
	get: return 1.0 + trait_of("neck_pressure") / 100.0
var action_time_factor: float:
	get: return 1.0 + 0.4 * trait_of("blinded")
var pleasure_factor: float:
	get: return 1.0 + 0.15 * trait_of("blinded")
var fall_factor: float:
	get: return 1.0 + 0.5 * trait_of("blinded")
var sealed_suit: bool:
	get: return _worn.has(Binding.SUIT_FRONT) and _worn[Binding.SUIT_FRONT].kind == Binding.Kind.LATEX_SUIT_II
var wearing_heels: bool:
	get: return not miracle_rank and (sealed_suit or is_worn(&"footwear"))

func effective_gag() -> Binding:
	if miracle_rank: return null
	return binding_at(Binding.SUIT_FRONT) if sealed_suit else binding_at(&"mouth")

func suit_hand(point: StringName) -> bool:
	return sealed_suit and point in Binding.SUIT_HANDS

func needs_puncture(point: StringName) -> bool:
	return suit_hand(point) and not binding_at(Binding.SUIT_FRONT).leaking

func pierce_suit(point: StringName) -> bool:
	if not needs_puncture(point): return false
	var suit := binding_at(Binding.SUIT_FRONT)
	if not suit.puncture(): return false
	settle_equipment()
	binding_notice.emit(Binding.SUIT_FRONT,suit,&"punctured")
	return true

var foot_slot_available: bool:
	get: return not K9.no_feet(self) and not wearing_heels

var can_hold_with_toes: bool:
	get: return foot_slot_available and forefoot_binding_count == 0

var active_effects: Array[int] = []
var restraint_count := 0
var worn_restraints := 0
var impairment_sources := 0
var leg_pieces := 0
# 只表示大臂还是小臂被绑（0–2），立绘和状态图标用；手部被绑由它推不出，玩法问 trait_of("arm_bound")。
var arm_impairment := 0
var upper_rope: Upper
var upper_back_method := -1
var palm_finger_count := 0
var hand_capacity := 2
var forefoot_binding_count := 0

func _init() -> void:
	for inner in Upper.INNER_SHOULDERS.values():
		_slot_parents[inner] = &""
	for region in REGIONS:
		for group in region.groups:
			for part in group.parts:
				if part.size() > 2:
					for leaf in part[2]:
						_slot_parents[leaf[0]] = part[0]
						slot_names[leaf[0]] = leaf[1]
				else:
					_slot_parents[part[0]] = &""
					slot_names[part[0]] = part[1]
	slot_names[&"armbinder"] = "双臂"
	slot_names[Binding.SUIT_BACK] = "背部"

func has_bindings(except_garter := false) -> bool:
	if except_garter:
		return not miracle_rank and (_worn.size() > 1 or (_worn.size() == 1 and not wears_garter()))
	return wears_garter() if miracle_rank else not _worn.is_empty()

func is_worn(slot: StringName) -> bool:
	if slot == Binding.SUIT_BACK and sealed_suit: return false
	return _worn.has(Binding.SUIT_FRONT if slot == Binding.SUIT_BACK else slot)

func covered_by_suit(slot: StringName) -> bool:
	if miracle_rank and slot == &"thigh_root" and wears_garter(): return false
	if sealed_suit: return slot not in [&"", &"eyes", Binding.SUIT_FRONT, Binding.SUIT_BACK]
	return is_worn(Binding.SUIT_FRONT) and slot not in [&"", Binding.SUIT_FRONT, Binding.SUIT_BACK,
		&"eyes", &"mouth", Binding.PLUG_CORE, Binding.MUZZLE, &"sole", &"toes", &"footwear"]

# Type II gives the movement effects of heels. Only real shoes displace toe gear.
func fitting_blocked(slot: StringName, check_layers := true) -> bool:
	if K9.blocks(self, slot): return true
	if slot == &"toes": return is_worn(&"footwear")
	return covered_for_tools(slot) if check_layers else covered_by_suit(slot)

func covered_for_tools(slot: StringName) -> bool:
	if slot in [Binding.BEADS,Binding.INSERT] and inner_cover(): return true
	return covered_by_suit(slot) or covered_by_armbinder(slot) or covered_by_tape(slot)

func covered_by_tape(slot: StringName) -> bool:
	return Binding.covered_by_tape(_worn, slot)

# Use the same exposed, destructible pieces for the opening preview and the live draw.
func tamper_candidates() -> Array[Binding]:
	var candidates: Array[Binding] = []
	for slot in _worn:
		var item := _worn[slot]
		if covered_for_tools(slot) or blocked_by_chastity(slot) or cuffed_wrist(item): continue
		if slot == Binding.PLUG_CORE or (slot == &"mouth" and is_worn(Binding.MUZZLE)): continue
		if item.trait_of("accessory") or item.trait_of("key_only") or item.trait_of("pull_out"): continue
		if item.k9_spec == Binding.K9Catalog.PLUS or item in candidates: continue
		if item.allows(Binding.Method.CUT) or item.allows(Binding.Method.STRUGGLE):
			candidates.append(item)
	return candidates

func begin_security_round(rng: RandomNumberGenerator) -> void:
	_last_slip = null
	var rank := Terms.rank("tag")
	if not rank and not Terms.rank("spare_cell"): return
	for item: Binding in _worn.values():
		item.tamper_tag = false
		if item.motor: item.motor.spare_used = false
	if not rank: return
	var pool := tamper_candidates()
	for i in mini(pool.size(), 1 if rank == 1 else 3):
		var index := rng.randi_range(0, pool.size() - 1)
		pool[index].tamper_tag = true
		pool.remove_at(index)
	settle_equipment()

func exposed_tape_slot() -> StringName:
	if covered_by_suit(Binding.TAPE_OUTER): return &""
	if is_worn(Binding.TAPE_OUTER): return Binding.TAPE_OUTER
	for point in Binding.TAPE_HANDS:
		if is_worn(point): return point
	return &""

func can_equip_tape(kind: Binding.Kind) -> bool:
	if is_worn(Binding.TAPE_OUTER) or covered_for_tools(Binding.TAPE_OUTER): return false
	if kind == Binding.Kind.TAPE_TOGETHER: return true
	return kind == Binding.Kind.TAPE_SEPARATE and not Binding.has_separate_tape(_worn) and not Binding.PALM_AND_FINGERS.any(is_worn)

var wearing_stocks: bool:
	get:
		var ankle := binding_at(&"ankle")
		return ankle != null and ankle.kind == Binding.Kind.ANKLE_STOCKS

func can_wear_suit() -> bool:
	if K9.present(self): return false
	return not wearing_stocks and (not upper_rope or upper_back_method in [-1, Upper.Back.STRAIGHT] or wearing_prayer_bag())

func fit_iron_suit() -> void:
	if K9.present(self): return
	if sealed_suit: return
	if is_worn(Binding.SUIT_FRONT): remove_binding(Binding.SUIT_FRONT)
	if wearing_stocks: remove_binding(&"ankle")
	if not can_wear_suit():
		straighten_upper_rope()
	equip_binding(Binding.SUIT_FRONT, Binding.Kind.LATEX_SUIT_II, false, false, false, false, 0.0, -1, false, true)

func jacket_upper() -> bool:
	var part := binding_at(Binding.JACKET_UPPER)
	return part != null and part.kind == Binding.Kind.JACKET_BAND

func jacket_wrist() -> bool:
	var part := binding_at(Binding.JACKET_WRIST)
	return part != null and part.kind == Binding.Kind.JACKET

func wearing_jacket() -> bool:
	return jacket_wrist() or jacket_upper()

# The full suit and every jacket plate already include a closed neckline.
func shows_collar() -> bool:
	return is_worn(&"neck") and not is_worn(&"suit") and not wearing_jacket()

func arm_cover_name() -> String:
	if K9.front(self): return binding_at(&"armbinder").display_name
	if wearing_prayer_bag(): return "背祷拘束袋"
	return "拘束衣" if wearing_jacket() else "单手套"

func wearing_prayer_bag() -> bool:
	var sleeve := binding_at(Binding.JACKET_WRIST)
	return sleeve != null and sleeve.kind == Binding.Kind.PRAYER_BAG

func prayer_pose() -> bool:
	return wearing_prayer_bag() or wearing_prayer_sleeve()

func can_unhook_bag() -> bool:
	return prayer_pose() and not is_worn(Binding.JACKET_UPPER) and not is_worn(Binding.SUIT_FRONT) and not binding_at(Binding.JACKET_WRIST).has_lock

func wearing_prayer_sleeve() -> bool:
	var sleeve := binding_at(&"armbinder")
	return sleeve != null and sleeve.kind == Binding.Kind.PRAYER_ARMBINDER

func _prepare_sleeve(item: Binding) -> void:
	if item.kind == Binding.Kind.PRAYER_ARMBINDER:
		for point in ARM_COVERAGE:
			erase_equipment(point, &"")
	elif upper_rope:
		# Both sleeve poses accept every rear rope site. Keep the surviving pieces and their wear.
		upper_rope.back = Binding.sleeve_back(item.kind)
	_move_shoulder_ropes(true)

func can_wear_armbinder(kind := Binding.Kind.ARMBINDER) -> bool:
	if K9.front(self): return false
	return not upper_rope or upper_rope.back == Binding.sleeve_back(kind)

# Keep the same rope pieces and wear when the straps take over the shoulder controls.
func _move_shoulder_ropes(inside: bool) -> void:
	for shoulder in SHOULDERS:
		var inner: StringName = Upper.INNER_SHOULDERS[shoulder]
		var source: StringName = shoulder if inside else inner
		var piece := binding_at(source)
		if piece and piece.upper_rope:
			_worn[inner if inside else shoulder] = piece
			_worn.erase(source)

func covered_by_armbinder(slot: StringName) -> bool:
	if K9.front(self): return K9.covers_arm(slot)
	if wearing_jacket(): return slot in ARM_COVERAGE or slot in SHOULDERS
	return is_worn(&"armbinder") and (slot in ARM_COVERAGE or slot in Upper.INNER_SHOULDERS.values())

func in_armbinder_contest(slot: StringName) -> bool:
	if K9.front(self): return false
	return not wearing_jacket() and is_worn(&"armbinder") and (slot == &"armbinder" or slot in ARM_COVERAGE or slot in BAND_SITES)

# A lock at the current strength floor makes a site ineligible until strength changes.
func arm_struggle_choices(strength_at: Callable) -> Dictionary[StringName, float]:
	if K9.front(self): return {}
	var rivals: Dictionary[StringName, float] = {}
	if wearing_jacket() or not is_worn(&"armbinder"):
		return rivals
	for point: StringName in [&"armbinder"] + ARM_COVERAGE + BAND_SITES.keys():
		var item := binding_at(point)
		if item and allows_active(item, Binding.Method.STRUGGLE) and item.struggle_damage_limit(strength_at.call(point)) > 0.0:
			rivals[point] = item.remaining_ratio(Binding.Method.STRUGGLE)
	return rivals

func arm_struggle_factor(slot: StringName, strength_at: Callable) -> float:
	if not in_armbinder_contest(slot):
		return 1.0
	return arm_choice_factor(slot, arm_struggle_choices(strength_at))

func arm_choice_factor(slot: StringName, choices: Dictionary[StringName, float]) -> float:
	if not choices.has(slot) or not is_equal_approx(choices[slot], choices.values().max()):
		return 0.0
	var blocked_sites := {}
	for point in ARM_COVERAGE + BAND_SITES.keys():
		if is_worn(point) and not covered_by_tape(point) and not choices.has(point):
			blocked_sites[BAND_SITES.get(point, point)] = true
	return maxf(0.0, 1.0 - 0.2 * blocked_sites.size()) * reinforcement_damage_factor(slot)

func reinforcement_damage_factor(slot: StringName) -> float:
	for band in BAND_SITES:
		if is_worn(band) and (band == slot or BAND_SITES[band] == slot):
			return 0.5
	return 1.0

func sleeve_allows_slip_attempt(sleeve: Binding) -> bool:
	if sleeve.kind == Binding.Kind.PRAYER_ARMBINDER or _failing(sleeve):
		return true
	for point in SHOULDERS:
		var strap := binding_at(point)
		if not strap or _failing(strap):
			return true
	return false

func _failing(item: Binding) -> bool:
	return item.state() == Binding.State.FAILING or item.state(Binding.Method.SLIP) == Binding.State.FAILING

func contact_profile(point: StringName) -> StringName:
	if point in Binding.SUIT_ZIPS: return Binding.SUIT_ZIPS[point].profile
	if point in [Binding.WAND, Binding.CHASTITY]: point = &"vagina_outer"
	if point == Binding.CHASTITY_BACK: point = &"anus"
	if point in Binding.EGG_SLOTS and is_worn(point):
		point = binding_at(point).egg_site
	if point == &"anus_inner": return &"anus"
	if point == &"nipples_outer": return &"nipples"
	if point == Binding.JACKET_WRIST and jacket_wrist(): return &"hand"
	point = BAND_SITES.get(point, point)
	match point:
		&"armbinder": return &"forearm"
		&"eyes", &"mouth", Binding.PLUG_CORE, Binding.MUZZLE, &"neck": return &"head"
		&"ankle", &"sole", &"toes", &"footwear": return &"foot"
	if Contact.PROFILES.has(point):
		return point
	var parent: StringName = _slot_parents.get(point, &"")
	return parent if Contact.PROFILES.has(parent) else &""

func standard_slot(slot: StringName) -> bool:
	return _slot_parents.has(slot)

func binding_at(slot: StringName) -> Binding:
	if slot == Binding.SUIT_BACK and sealed_suit: return null
	return _worn.get(Binding.SUIT_FRONT if slot == Binding.SUIT_BACK else slot)

# Saves, fitting and the finale use the physical binding. Gameplay reads its active effect.
func effective_binding_at(slot: StringName) -> Binding:
	var item := binding_at(slot)
	if miracle_rank and item and item.kind != Binding.Kind.GARTER: return null
	return item

func shackle_strength_penalty() -> int:
	var penalty := 0
	for slot in [&"wrist", &"ankle"]:
		var piece := effective_binding_at(slot)
		if piece and piece.trait_of("weakens") > 0: penalty += 1
	return penalty

func has_harness_gag() -> bool:
	var gag := binding_at(&"mouth")
	return gag != null and gag.kind == Binding.Kind.HARNESS_GAG

func face_hook_exposed(slot: StringName) -> bool:
	if slot in [&"mouth", Binding.PLUG_CORE] and is_worn(Binding.MUZZLE): return false
	# The insert and the empty socket share one point on the portrait.
	if slot == &"mouth" and is_worn(Binding.PLUG_CORE): return false
	var item := binding_at(slot)
	return item != null and not item.hook_target(slot).is_empty() and not covered_for_tools(slot)

func muzzle_state() -> int:
	var cover := binding_at(Binding.MUZZLE)
	# Progress on either track can loosen the cover.
	return maxi(cover.state(), cover.state(Binding.Method.SLIP)) if cover else Binding.MUZZLE_STRUGGLE.size()

func muzzle_factor() -> float:
	var stage := muzzle_state()
	return Binding.MUZZLE_STRUGGLE[stage] if stage < Binding.MUZZLE_STRUGGLE.size() else 1.0

func muzzle_hint() -> String:
	var factor := muzzle_factor()
	return tr("口套紧勒 · 无法挣扎口套和口球") if factor == 0.0 else tr("口套和口球挣扎伤害 −%d%%") % roundi((1.0 - factor) * 100)

func harness_secures_blindfold(item: Binding) -> bool:
	if item.kind != Binding.Kind.BLINDFOLD:
		return false
	var mouth := binding_at(&"mouth")
	return mouth != null and mouth.trait_of("head_harness") > 0

func upper_slip_factor(item: Binding) -> float:
	if not item or not item.upper_rope:
		return 1.0
	var secured := item == binding_at(&"mid_upper_arm")
	if item.upper_rope.front == Upper.Front.JAPANESE and item == binding_at(&"above_elbow"):
		secured = true
	if item.upper_rope.back == Upper.Back.JAPANESE and (item == binding_at(&"mid_forearm") or item == binding_at(Upper.WRIST_SLOT)):
		secured = true
	if not secured: return 1.0
	var shoulders := 0
	for point in Upper.INNER_SHOULDERS.values() if is_worn(&"armbinder") else SHOULDERS:
		if is_worn(point): shoulders += 1
	return 1.0 - 0.5 * shoulders

func cuffed_wrist(item: Binding) -> bool:
	var wrist := binding_at(&"wrist")
	return item != null and item == binding_at(Upper.WRIST_SLOT) and wrist != null and wrist.kind == Binding.Kind.HANDCUFFS

func _direct_slip_factor(item: Binding) -> float:
	var factor := 0.5 if harness_secures_blindfold(item) else upper_slip_factor(item)
	return factor * (2.0 if item.hook_assisted else 1.0)

func other_restraint_levels(point: StringName) -> int:
	var region := contact_profile(point)
	var total := 0
	for slot in _worn:
		var item := binding_at(slot)
		if slot != point and slot not in [&"footwear", &"armbinder"] and item.trait_of("accessory") == 0 and not item.gear and contact_profile(slot) == region:
			total += item.difficulty
	return total

func allows_active(item: Binding, method: Binding.Method, dexterity := 0, check_fit := true) -> bool:
	if item.trait_of("inserted") > 0 and inner_cover(): return false
	if is_worn(Binding.SUIT_FRONT) or is_worn(Binding.TAPE_OUTER):
		var point = _worn.find_key(item)
		if point != null and (covered_by_suit(point) or covered_by_tape(point)): return false
	if item.kind == Binding.Kind.PLUG_CORE:
		var plug := binding_at(&"mouth")
		return plug != null and plug.trait_of("plug_socket") > 0 and item.allows(method)
	if method == Binding.Method.STRUGGLE and item.trait_of("under_muzzle") > 0 and muzzle_factor() == 0.0:
		return false
	if method == Binding.Method.STRUGGLE and cuffed_wrist(item):
		return false
	if method == Binding.Method.STRUGGLE and item.gear and item.gear.struggle_requires_palm_and_fingers and palm_finger_count > 0:
		return false
	if method == Binding.Method.SLIP:
		if item.trait_of("sleeve") > 0 and not sleeve_allows_slip_attempt(item): return false
		if upper_slip_factor(item) == 0.0: return false
	return item.allows(method, dexterity, check_fit)

func default_kind(slot: StringName) -> Binding.Kind:
	return Binding.kind_for(slot, primary_family)

func allows_kind(kind: Binding.Kind) -> bool:
	if at_home: return true
	if Binding.Traits.of(kind, "k9"): return Terms.rank("k9_mode") > 0
	if kind == Binding.Kind.PRAYER_BAG: return primary_family == Binding.Family.ROPE
	# 不挑主材质的件两套装束通用：眼罩和标准单手套组件。
	if Binding.Traits.of(kind, "any_material"): return true
	var material: int = Binding.Traits.row(kind).family
	return material not in [Binding.Family.LEATHER, Binding.Family.ROPE] or material == primary_family

func sample_kinds(slot: StringName, full_catalog := false) -> Array:
	if slot in [Binding.WAND, Binding.PLUG_CORE] or not standard_slot(slot) or slot in Upper.INNER_SHOULDERS.values() or slot in Binding.EGG_SLOTS or slot in Binding.EGG_SITES or slot in SHOULDERS or slot in BAND_SITES or slot == Upper.WRIST_SLOT:
		return []
	# Persistent console rows include temporarily blocked choices. Equipping always rechecks.
	var filtered := not full_catalog or not BuildMode.allows_tools()
	if filtered and slot == &"wrist" and is_worn(Upper.WRIST_SLOT): return [Binding.Kind.HANDCUFFS]
	if slot == Binding.MUZZLE:
		return [Binding.Kind.MUZZLE] if not filtered or has_harness_gag() else []
	if slot == &"mouth":
		return Binding.CHOICES_BY_SLOT[slot].duplicate()
	var kind := default_kind(slot)
	if slot in Binding.TAPE_SLOTS:
		return [kind] if not filtered or can_equip_tape(kind) else []
	if filtered and covered_by_tape(slot): return []
	if filtered and slot == &"armbinder" and not can_wear_armbinder():
		return [Binding.Kind.PRAYER_BAG] if allows_kind(Binding.Kind.PRAYER_BAG) and can_wear_armbinder(Binding.Kind.PRAYER_BAG) else []
	var options := [kind]
	if slot == &"neck":
		options.append(Binding.Kind.BELL_COLLAR)
		if preload("res://factory/display_options.gd").shock_collar_enabled: options.append(Binding.Kind.SHOCK_COLLAR)
	if slot == Binding.SUIT_FRONT and BuildMode.allows_tools(): options.append(Binding.Kind.LATEX_SUIT_II)
	if (Binding.Traits.of(kind, "plain_tie") or Binding.Traits.of(kind, "crotch")) and BuildMode.allows_tools():
		var other := Binding.Family.LEATHER if primary_family == Binding.Family.ROPE else Binding.Family.ROPE
		options.append(Binding.kind_for(slot, other))
	match slot:
		&"nipples": options.append_array(Binding.CHOICES_BY_SLOT[slot])
		&"armbinder":
			options.append_array(Binding.CHOICES_BY_SLOT[slot])
			if not filtered or (allows_kind(Binding.Kind.PRAYER_ARMBINDER) and not upper_rope):
				options.append(Binding.Kind.PRAYER_ARMBINDER)
			if not filtered or (upper_rope and allows_kind(Binding.Kind.PRAYER_BAG)):
				options.append(Binding.Kind.PRAYER_BAG)
	if Binding.CUFFS_BY_SLOT.has(slot):
		options.append_array(Binding.CUFFS_BY_SLOT[slot])
	if filtered and upper_rope: options.erase(Binding.Kind.JACKET)
	if filtered and slot in Binding.CHEST_SLOTS and not can_equip_chest_rope():
		options.erase(Binding.Kind.ROPE)
	return options

func sample_options(slot: StringName, full_catalog := false) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	for kind in sample_kinds(slot, full_catalog):
		var template := Binding.Traits.row(kind)
		var label: String = Binding.belt_name(kind, false, false, slot)
		options.append({"kind": kind, "advanced": false, "dildo_gag": false, "name": label})
		if Binding.Traits.of(kind, "upgradable"):
			options.append({"kind": kind, "advanced": true, "dildo_gag": false, "name": Binding.belt_name(kind, true, false, slot)})
		if template.has("dildo_name"):
			options.append({"kind": kind, "advanced": false, "dildo_gag": true, "name": template.dildo_name})
	return options

# Count each layer's restricted sites. Upper ropes, straps and reinforcement
# bands already have one slot per surviving piece. Zippers are not extra sites.
static func coverage_count(point: StringName) -> int:
	if point == Binding.CHASTITY: return 2
	if point == Binding.CHASTITY_BACK: return 0
	if point == &"footwear" or point == Binding.SUIT_BACK: return 0
	if point == Binding.SUIT_FRONT:
		return LIMBS[0].size() + LIMBS[1].find(&"ankle") + 1
	if point == &"armbinder": return LIMBS[0].size()
	if point in Binding.TAPE_SLOTS: return Binding.PALM_AND_FINGERS.size()
	# Live gear has both aliases. Saves and inspections keep only the first.
	var belt_sites: Array = Binding.Traits.row(Binding.Kind.CROTCH_BELT).gear.covered
	if point in belt_sites: return belt_sites.size() if point == belt_sites[0] else 0
	return 1

# Loadouts and decoy lock maps both retain slot keys, including unlocked items.
# Inspections also check accessories that do not affect expression or decay.
static func missing_inspection_site(previous: Dictionary, current: Dictionary) -> bool:
	# A newly fitted suit or sleeve covers the underlying sites, never the forefoot.
	var new_suit := current.has(Binding.SUIT_FRONT) and not previous.has(Binding.SUIT_FRONT)
	var new_sleeve := current.has(&"armbinder") and not previous.has(&"armbinder")
	for point in previous:
		if current.has(point): continue
		if (new_suit or new_sleeve) and point in ARM_COVERAGE: continue
		if new_suit and point in LIMBS[1] and point not in [&"sole", &"toes"]: continue
		return true
	return false

static func inspection_total(slots: Dictionary) -> int:
	var total := 0
	for point in slots:
		total += coverage_count(point)
	return total

func restraint_total() -> int:
	if miracle_rank: return int(wears_garter())
	return inspection_total(_worn)

# Track locked sites separately from the item count, including lockable footwear.
func inspection_locks() -> Dictionary[StringName, bool]:
	var locks: Dictionary[StringName, bool] = {}
	for point in _worn:
		var item := effective_binding_at(point)
		if not item: continue
		if not item.gear or point == item.gear.covered[0]:
			locks[point] = item.locked_at(point)
			if point == Binding.SUIT_FRONT and not sealed_suit: locks[Binding.SUIT_BACK] = item.locked_at(Binding.SUIT_BACK)
	return locks

# Keep a detached copy. A later cut can destroy both durability tracks on the live item.
static func _copy_wear(item: Binding, saved: Binding) -> void:
	saved.has_lock = item.has_lock
	saved.tamper_tag = item.tamper_tag
	saved.worn_fit = item.worn_fit
	saved.was_cut = item.was_cut
	saved.max_durability = item.max_durability
	saved.durability = item.durability
	saved.slip_max_durability = item.slip_max_durability
	saved.slip_durability = item.slip_durability
	saved.oiled_slips = item.oiled_slips

func inspection_snapshot() -> Dictionary[StringName, Binding]:
	var snapshot: Dictionary[StringName, Binding] = {}
	var saved_rope := Upper.new(upper_rope.front, upper_rope.back, upper_rope.grade) if upper_rope else null
	for point in _worn:
		var item := effective_binding_at(point)
		if not item or point == &"footwear" or (item.gear and point != item.gear.covered[0]):
			continue
		var saved:= Binding.new(item.kind, item._practice_level, item.advanced, item.k9_spec)
		saved.is_chest_rope = item.is_chest_rope
		if item.upper_rope: saved.upper_rope = saved_rope
		saved.egg_site = item.egg_site
		if item.motor: saved.motor.restore(item.motor.snapshot())
		saved.navy = item.navy
		if item.shock: saved.shock.restore(item.shock.snapshot())
		saved.dildo_gag = item.dildo_gag
		saved.suit_locks = item.suit_locks
		saved.leaking = item.leaking
		saved.zipper_open = item.zipper_open
		_copy_wear(item, saved)
		if item.liner:
			saved.liner = Binding.new(Binding.Kind.ARMBINDER, item.liner._practice_level)
			_copy_wear(item.liner, saved.liner)
		saved.charm = item.charm
		saved.charm_elapsed = item.charm_elapsed
		if item.storage_gains:
			saved.storage_gains.assign(item.storage_gains)
			saved.set_storage_load(0)
			if saved.durability <= 0.0 or saved.slip_durability <= 0.0: continue
		snapshot[point] = saved
	return snapshot

# The inspection consumes this snapshot and records a fresh one after punishment.
func restore_missing(snapshot: Dictionary[StringName, Binding]) -> void:
	if miracle_rank >= 2: return
	var restored: Array[StringName] = []
	# Restore hand layers from the inside out, then the sleeve before its straps.
	var points := snapshot.keys()
	# Resolve both arm anchors and the inner ring before restoring a chest rope.
	for slot in Binding.CHEST_SLOTS:
		if snapshot.has(slot) and Binding.is_chest_rope_at(slot, snapshot[slot].kind):
			points.erase(slot)
			points.append(slot)
	if snapshot.has(Binding.BEADS):
		points.erase(Binding.BEADS)
		points.append(Binding.BEADS)
	if snapshot.has(Binding.PLUG_CORE):
		points.erase(Binding.PLUG_CORE)
		points.append(Binding.PLUG_CORE)
	if snapshot.has(Binding.MUZZLE):
		points.erase(Binding.MUZZLE)
		points.append(Binding.MUZZLE)
	if snapshot.has(Binding.WAND):
		points.erase(Binding.WAND)
		points.append(Binding.WAND)
	if snapshot.has(Binding.SUIT_FRONT):
		points.erase(Binding.SUIT_FRONT)
		points.append(Binding.SUIT_FRONT)
	for point in [&"armbinder", Binding.TAPE_OUTER, &"palm", &"fingers"]:
		if snapshot.has(point):
			points.erase(point)
			points.push_front(point)
	if snapshot.has_all(Binding.TAPE_HANDS) and can_equip_tape(Binding.Kind.TAPE_SEPARATE):
		for point in Binding.TAPE_HANDS:
			install_binding(point, snapshot[point])
			restored.append(point)
	for point in points:
		var saved := snapshot[point]
		# Inspections count the player's garter but cannot mint another copy of it.
		if saved.kind == Binding.Kind.GARTER or saved.trait_of("k9") > 0: continue
		if K9.blocks(self, point) or (saved.upper_rope and K9.front(self)): continue
		if saved.kind == Binding.Kind.ANAL_HOOK and not has_hook_anchor(): continue
		if point == Binding.WAND and not is_worn(&"thigh_root"): continue
		if Binding.is_chest_rope_at(point, saved.kind) and (not can_equip_chest_rope() or is_worn(chest_belt_slot())): continue
		if point in Binding.TAPE_HANDS or covered_by_tape(point): continue
		if point == Binding.TAPE_OUTER and not can_equip_tape(saved.kind): continue
		if (point == &"toes" and fitting_blocked(point)) or not allows_kind(saved.kind):
			continue
		if point == Upper.WRIST_SLOT and not _wrist_accepts_rope(): continue
		if point == &"wrist" and saved.kind != Binding.Kind.HANDCUFFS and is_worn(Upper.WRIST_SLOT): continue
		if saved.kind == Binding.Kind.ANKLE_STOCKS and is_worn(Binding.SUIT_FRONT): continue
		if saved.kind == Binding.Kind.PRAYER_ARMBINDER and upper_rope: continue
		if saved.kind == Binding.Kind.JACKET_BAND:
			if is_worn(Binding.JACKET_WRIST) and not jacket_wrist(): continue
		elif point in BAND_SITES or saved.kind == Binding.Kind.SHOULDER_STRAP:
			if not is_worn(&"armbinder") or wearing_jacket(): continue
		if point != &"armbinder" and (wearing_jacket() or wearing_prayer_sleeve()) and covered_by_armbinder(point): continue
		var target: StringName = point
		if point in Binding.CHEST_SLOTS and saved.trait_of("nipple_ring") == 0: target = chest_belt_slot()
		if saved.upper_rope:
			if wearing_prayer_sleeve(): continue
			if is_worn(&"armbinder") and saved.upper_rope.back != Binding.sleeve_back(binding_at(&"armbinder").kind): continue
			if upper_rope:
				if upper_rope.front != saved.upper_rope.front or upper_rope.back != saved.upper_rope.back or upper_rope.grade != saved.upper_rope.grade:
					continue
				saved.upper_rope = upper_rope
			if is_worn(&"armbinder"): target = Upper.INNER_SHOULDERS.get(point, point)
			elif point in Upper.INNER_SHOULDERS.values(): target = Upper.INNER_SHOULDERS.find_key(point)
		var current := binding_at(target)
		if saved.trait_of("nipple_ring") > 0:
			if not can_fit_ring(saved.kind): continue
			if not nipple_rings: current = null
		if current:
			if current.trait_of("key_only") > 0 or current.upper_rope or current.kind == saved.kind:
				continue
			if saved.kind == Binding.Kind.PRAYER_ARMBINDER and current.kind == Binding.Kind.ARMBINDER:
				saved.liner = current
			else:
				erase_equipment(target)
		if saved.trait_of("sleeve") > 0:
			_prepare_sleeve(saved)
		elif target == Binding.SUIT_FRONT and not wearing_stocks and not can_wear_suit():
			# A suit can also have been issued without a sleeve.
			# Straighten in place: straighten_upper_rope() settles, and this restore settles once at the end.
			upper_rope.back = Upper.Back.STRAIGHT
		if install_binding(target, saved):
			restored.append(point)
	if restored.is_empty():
		return
	var sleeve := binding_at(&"armbinder")
	if sleeve and sleeve.trait_of("sleeve") > 0:
		sleeve.reinforcements.clear()
		for band in BAND_SITES:
			if is_worn(band):
				sleeve.reinforcements.append(binding_at(band))
	settle_equipment()
	for point in restored:
		if point != &"shoulder_right" or snapshot[point].upper_rope:
			binding_equipped.emit(snapshot[point])
			binding_notice.emit(point, snapshot[point], &"restored")

func _restore_fit(item: Binding) -> bool:
	var fit := item.worn_fit
	if item.trait_of("slip_track") == 0: fit.y = 0.0
	# Vector2 stores the original fit at single precision. Rounding is not escape wear.
	var loose := item.durability < fit.x and not is_equal_approx(item.durability,fit.x)
	var slipping := item.slip_durability < fit.y and not is_equal_approx(item.slip_durability,fit.y)
	if not loose and not slipping: return false
	item.max_durability = maxf(item.max_durability,fit.x)
	item.durability = maxf(item.durability,fit.x)
	item.slip_max_durability = maxf(item.slip_max_durability,fit.y)
	item.slip_durability = maxf(item.slip_durability,fit.y)
	return true

func retighten_site(slot: StringName) -> bool:
	var item := binding_at(slot)
	if not item or item.trait_of("key_only") > 0 or item.trait_of("accessory") > 0 or item.trait_of("tape") > 0 or item.zipper_open: return false
	if slot in [Binding.SUIT_FRONT, Binding.SUIT_BACK] or covered_for_tools(slot) or blocked_by_chastity(slot): return false
	if not _restore_fit(item): return false
	settle_equipment(false)
	return true

func upgrade_site(slot: StringName, ceiling: int) -> bool:
	var item := binding_at(slot)
	if not item or item.trait_of("upgradable") == 0 or item._practice_level > 0: return false
	if item.level >= ceiling or item.level not in [2,3] or covered_for_tools(slot) or blocked_by_chastity(slot): return false
	# Preserve the worn instance, both escape tracks and the original fitting.
	if item.level == 2: item.advanced = true
	else: item.navy = true
	settle_equipment()
	return true

func retighten_tension() -> int:
	if miracle_rank: return 0
	var changed := 0
	for item: Binding in active_gear:
		if item.trait_of("accessory") > 0 or not active_gear[item].has_tension: continue
		if _restore_fit(item): changed += 1
	if changed: settle_equipment(false)
	return changed

func reinforce_all() -> void:
	if miracle_rank: return
	var seen := {}
	for item in _worn.values():
		if seen.has(item) or item.trait_of("accessory") > 0: continue
		seen[item] = true
		item.receive_escape_damage(-0.2 * item.initial_for(Binding.Method.STRUGGLE), Binding.Method.STRUGGLE, true)
		if item.trait_of("lockable") > 0: item.has_lock = true
	settle_equipment()

func apply_belt_preset(advanced: bool, navy := false) -> void:
	if not BuildMode.allows_tools(): return
	# Keep the underlying two-colour choice while the blue override is active.
	if not navy: belt_preset.set_black(advanced)
	belt_preset.set_navy(navy)
	for slot in _worn:
		var item := _worn[slot]
		if item.trait_of("upgradable") == 0 or (item.gear and slot != item.gear.covered[0]): continue
		# A loaded or patrol-equipped blue item can differ from the saved preset.
		item.set_belt_grade(item.advanced if navy else advanced, navy)
	settle_equipment()

func set_sample_fit(slot: StringName, percent: int) -> void:
	if not BuildMode.allows_tools() or percent < 1 or percent > roundi(Binding.MAX_TIGHTEN_RATIO * 100):
		return
	var item := binding_at(slot)
	if not item or item.trait_of("accessory") > 0 or covered_by_suit(slot) or covered_by_tape(slot) or slot in Binding.SUIT_ZIPS: return
	fit_site(slot, percent / 100.0, true)

# Re-fit a worn piece and settle whatever depends on how tight it is.
func fit_site(slot: StringName, ratio: float, keep_modifiers := false) -> void:
	var item := binding_at(slot)
	if not item: return
	item.set_fit(ratio, keep_modifiers)
	settle_equipment(false)

func set_sample_worn(slot: StringName, worn: bool, kind := -1, dildo_gag := false, advanced := belt_preset.black) -> void:
	if not BuildMode.allows_tools(): return
	if not worn and kind == Binding.Kind.JACKET and wearing_jacket() and not covered_by_suit(slot):
		erase_equipment(Binding.JACKET_UPPER)
		erase_equipment(Binding.JACKET_WRIST)
		settle_equipment()
		return
	if fitting_blocked(slot) or slot == Binding.SUIT_BACK:
		return
	if worn:
		equip_binding(slot, kind, dildo_gag, false, advanced, belt_preset.navy, 0.0, -1, true)
	else:
		var item := binding_at(slot)
		if kind != -1 and (not item or item.kind != kind or item.dildo_gag != dildo_gag):
			return
		if erase_equipment(slot): settle_equipment()

func remove_sample_tape_pair() -> void:
	if not BuildMode.allows_tools() or covered_for_tools(Binding.TAPE_HANDS[0]): return
	if not Binding.has_separate_tape(_worn): return
	for slot in Binding.TAPE_HANDS:
		erase_equipment(slot)
	settle_equipment()

func can_equip_upper_rope(back: int, sample := false, replace_wrist := false, upgrade_to := 0) -> bool:
	if K9.front(self): return false
	if is_worn(Binding.SUIT_FRONT) or back not in Upper.Back.values(): return false
	if wearing_jacket() or wearing_prayer_sleeve(): return false
	if is_worn(&"armbinder") and (sample or back != Binding.sleeve_back(binding_at(&"armbinder").kind)): return false
	if sample: return BuildMode.allows_tools()
	if not allows_kind(Binding.Kind.UPPER_ROPE): return false
	if upper_rope:
		if upper_rope.back == back:
			if upgrade_to <= upper_rope.grade: return false
		elif back != Upper.Back.STRAIGHT: return false
	if not replace_wrist and not _wrist_accepts_rope(): return false
	for point in Upper.slots_for(back, is_worn(&"armbinder")):
		if is_worn(point) and not binding_at(point).upper_rope: return false
	return true

func _wrist_accepts_rope() -> bool:
	return not is_worn(&"wrist") or binding_at(&"wrist").kind == Binding.Kind.HANDCUFFS

func can_refit_upper_rope(wrist_will_be_cuffed := false, sample := false) -> bool:
	if is_worn(Binding.SUIT_FRONT) or not upper_rope or (not sample and not allows_kind(Binding.Kind.UPPER_ROPE)): return false
	for point in Upper.slots_for(upper_rope.back, is_worn(&"armbinder")):
		if sample:
			if can_set_sample_upper_piece(point, true): return true
		elif not is_worn(point) and (point != Upper.WRIST_SLOT or wrist_will_be_cuffed or _wrist_accepts_rope()):
			return true
	return false

func refit_upper_rope(fit: float, sample := false, wrist_fit := 0.0, upgrade_to := 0) -> bool:
	if not is_finite(fit) or fit <= 0.0 or fit > Binding.MAX_TIGHTEN_RATIO: return false
	if upper_rope and upgrade_to > upper_rope.grade:
		# The new set must fit without removing a separate wrist restraint or changing the pose.
		if upgrade_to > 4 or miracle_rank >= 2 or not can_equip_upper_rope(upper_rope.back,false,false,upgrade_to): return false
		_fit_upper_rope(Upper.new(upper_rope.front,upper_rope.back,upgrade_to),fit,true,wrist_fit)
		return true
	if not can_refit_upper_rope(false,sample): return false
	_fit_upper_rope(upper_rope, fit, false, wrist_fit)
	return true

func equip_upper_rope(front: int, back: int, grade := 2, fit := 1.0, sample := false, wrist_fit := 0.0, replace_wrist := false) -> bool:
	if miracle_rank >= 2: return false
	if front not in Upper.Front.values() or grade < 2 or grade > 4 or not is_finite(fit) or fit <= 0.0 or fit > Binding.MAX_TIGHTEN_RATIO:
		return false
	if not can_equip_upper_rope(back, sample, replace_wrist):
		return false
	# Replace the whole set before settling and emitting notices.
	erase_upper_rope()
	_fit_upper_rope(Upper.new(front, back, grade), fit, true, wrist_fit)
	return true

func can_set_sample_upper_piece(slot: StringName, worn: bool) -> bool:
	if is_worn(Binding.SUIT_FRONT) or is_worn(&"armbinder") or not BuildMode.allows_tools() or not upper_rope or slot not in Upper.slots_for(upper_rope.back):
		return false
	var current := binding_at(slot)
	if not worn: return current != null and current.upper_rope == upper_rope
	if current: return false
	return slot != Upper.WRIST_SLOT or _wrist_accepts_rope()

func set_sample_upper_piece(slot: StringName, worn: bool) -> bool:
	if not can_set_sample_upper_piece(slot, worn): return false
	if not worn: return remove_binding(slot)
	return commit_binding(slot, _upper_piece(upper_rope, 1.0))

func _upper_piece(combo: Upper, fit: float) -> Binding:
	var piece := Binding.new(Binding.Kind.UPPER_ROPE, combo.grade)
	piece.upper_rope = combo
	piece.set_fit(fit)
	return piece

func _fit_upper_rope(combo: Upper, fit: float, replace: bool, wrist_fit: float) -> void:
	var first: Binding
	for point in Upper.slots_for(combo.back, is_worn(&"armbinder")):
		if is_worn(point):
			if not replace: continue
			erase_equipment(point, &"")
		if point == Upper.WRIST_SLOT and not _wrist_accepts_rope():
			if not replace: continue
			erase_equipment(&"wrist", &"")
		var use_wrist_fit: bool = point == Upper.WRIST_SLOT and wrist_fit > 0.0 and not is_worn(&"wrist")
		var piece := _upper_piece(combo, wrist_fit if use_wrist_fit else fit)
		_wear_new(point, piece)
		if not first: first = piece
	settle_equipment()
	binding_equipped.emit(first)
	binding_notice.emit(&"", first, &"equipped" if replace else &"restored")

# Strip the rope set without settling: call settle_equipment() afterwards.
func erase_upper_rope(announce := false) -> void:
	if not upper_rope: return
	var removed_set := announce
	for point in Upper.slots_for(upper_rope.back, is_worn(&"armbinder")):
		var piece := binding_at(point)
		if piece and piece.upper_rope:
			erase_equipment(point, &"", removed_set)
			if announce:
				_notice_unsettled(&"", piece, &"removed")
				announce = false

func remove_upper_rope() -> bool:
	if is_worn(Binding.SUIT_FRONT) or is_worn(&"armbinder") or not BuildMode.allows_tools() or not upper_rope: return false
	erase_upper_rope(true)
	settle_equipment()
	return true

func equip_binding(slot: StringName, kind := -1, dildo_gag := false, locked := false, advanced := false, navy := false, fit := 0.0, alert_tier := -1, sample := false, controlled := false, charm_rng: RandomNumberGenerator = null) -> void:
	if miracle_rank >= 2: return
	if not controlled and blocked_by_chastity(slot): return
	# High-alert custody can fit a collar after the escort has already secured a suit.
	var custody_collar := controlled and slot == &"neck" and kind == Binding.Kind.SHOCK_COLLAR
	if (fitting_blocked(slot, false) and not custody_collar) or slot == Binding.SUIT_BACK: return
	if slot in Binding.TAPE_SLOTS:
		var tape_kind := default_kind(slot)
		if kind not in [-1, tape_kind] or dildo_gag or not can_equip_tape(tape_kind): return
		# Publish one equipment change after both hands have been wrapped.
		var first := Binding.TAPE_HANDS[0] if tape_kind == Binding.Kind.TAPE_SEPARATE else Binding.TAPE_OUTER
		var tape := Binding.new(tape_kind)
		if fit > 0.0: tape.set_fit(fit)
		if tape_kind == Binding.Kind.TAPE_SEPARATE:
			var other := Binding.new(tape_kind)
			if fit > 0.0: other.set_fit(fit)
			_wear_new(Binding.TAPE_HANDS[1], other)
		commit_binding(first, tape)
		return
	if slot == Binding.SUIT_FRONT and (not can_wear_suit() or is_worn(slot)): return
	if kind >= 0 and Binding.Traits.of(kind, "insert_pulse"):
		if slot == Binding.INSERT: equip_insert(alert_tier,controlled,kind)
		return
	if kind in [-1,Binding.Kind.VIBRATION_EGG] and slot in Binding.EGG_SITES:
		equip_egg(slot, alert_tier,controlled)
		return
	if slot in Binding.CHEST_SLOTS and (kind == -1 or Binding.Traits.of(kind, "plain_tie") == 2):
		slot = chest_belt_slot()
	if slot != &"armbinder" and covered_by_armbinder(slot) and (wearing_jacket() or wearing_prayer_sleeve() or fit <= 0.0):
		return
	var current := binding_at(slot)
	if Binding.Traits.of(kind, "nipple_ring") and slot == &"nipples" and current:
		if current.trait_of("nipple_ring") == 0:
			current = null
		elif current.kind != kind and not can_fit_ring(kind):
			return
	if current and (current.trait_of("key_only") > 0 or current.upper_rope) and not (sample and BuildMode.allows_tools()):
		return
	if current and current.kind != Binding.Kind.GARTER and kind == -1 and fit <= 0.0:
		return
	var desired := default_kind(slot) if kind == -1 else kind as Binding.Kind
	if (not (controlled and slot==Binding.SUIT_FRONT and desired==Binding.Kind.LATEX_SUIT_II) and not sample_kinds(slot).has(desired)) or (dildo_gag and not Binding.Traits.row(desired).has("dildo_name")):
		return
	# Only a manual whitebox fitting may cross the run's material boundary.
	if not allows_kind(desired) and not (sample and BuildMode.allows_tools()):
		return
	if desired == Binding.Kind.JACKET and upper_rope: return
	if slot == Binding.JACKET_WRIST and wearing_jacket() and desired != Binding.Kind.JACKET:
		if fit <= 0.0 and not sample: return
		erase_equipment(Binding.JACKET_UPPER, &"")
		erase_equipment(Binding.JACKET_WRIST, &"")
		current = null
	if slot == Binding.MUZZLE and current: return
	var swap_wrap := sample and current != null and current.kind != desired and current.trait_of("crotch") > 0 and Binding.Traits.of(desired, "crotch") > 0
	if current and (current.kind == Binding.Kind.GARTER or fit > 0.0 or swap_wrap or (slot == &"neck" and current.kind != desired) or (Binding.Traits.of(desired, "nipple_ring") and current.kind != desired)):
		erase_equipment(slot, &"")
		current = null
	if current and current.kind == desired:
		var want_advanced := advanced and Binding.Traits.of(desired, "upgradable") > 0
		if current.dildo_gag != dildo_gag or current.advanced != want_advanced or current.navy != navy:
			current.dildo_gag = dildo_gag
			current.set_belt_grade(want_advanced, navy)
			settle_equipment()
		return
	var level := 0
	if fit > 0.0 and not Binding.Traits.of(desired, "upgradable") and Binding.Traits.row(desired).grade > 0:
		level = 4 if navy else (3 if advanced else 2)
	if slot == Binding.MUZZLE:
		level = binding_at(&"mouth").level
		navy = false
		advanced = false
	var item := Binding.new(desired, level, advanced)
	item.navy = navy
	if slot == &"neck" and charm_rng: item.roll_charm(charm_rng)
	if item.motor: item.motor.configure(motor_tier(alert_tier))
	if item.shock: item.shock.configure(motor_tier(alert_tier))
	if fit > 0.0: item.set_fit(fit)
	item.dildo_gag = dildo_gag
	if desired == Binding.Kind.JACKET:
		if current: erase_equipment(slot, &"")
		# The jacket replaces the arm assembly, including the inner wrist and hand bindings.
		for point in ARM_COVERAGE + SHOULDERS:
			erase_equipment(point, &"")
		var band := Binding.new(Binding.Kind.JACKET_BAND)
		if fit > 0.0: band.set_fit(fit)
		band.has_lock = locked
		_wear_new(Binding.JACKET_UPPER, band)
	if item.trait_of("sleeve") > 0:
		if current:
			erase_equipment(slot)
		_prepare_sleeve(item)
		if item.trait_of("sleeve") >= 2:
			for band in BAND_SITES:
				var belt := Binding.new(Binding.Kind.REINFORCEMENT_BELT, item.level)
				if fit > 0.0: belt.set_fit(fit)
				belt.has_lock = locked
				_wear_new(band, belt)
				item.reinforcements.append(belt)
		for shoulder in SHOULDERS:
			var strap := Binding.new(Binding.Kind.SHOULDER_STRAP, level)
			strap.has_lock = locked
			if fit > 0.0: strap.set_fit(fit)
			_wear_new(shoulder, strap)
	if desired == Binding.Kind.HIGH_HEELS:
		erase_equipment(&"toes")
		# Uniform fittings retain the outer wrap. Heel traps still strip both layers.
		if not controlled: erase_equipment(&"sole")
	if locked and item.trait_of("lockable") > 0:
		item.has_lock = true
	commit_binding(slot,item)

# Restores and inspection snapshots bypass first-wear bonuses.
func _wear_new(slot: StringName, item: Binding) -> bool:
	# Scale both original tracks before the slot can disable slip or apply a skill.
	if _outfit_fit_scale != 1.0 and not item.trait_of("accessory"):
		var ratio := item.remaining_ratio(Binding.Method.STRUGGLE) * _outfit_fit_scale
		item.set_fit(minf(ratio,Binding.MAX_TIGHTEN_RATIO))
	if not install_binding(slot,item): return false
	if item.trait_of("slip_track") > 0 and slip_head_start.is_valid():
		var ratio: float = slip_head_start.call()
		item.receive_escape_damage(item.initial_for(Binding.Method.SLIP)*ratio,Binding.Method.SLIP,false)
	# Capture the actual fitting after the first-wear skill, before any later damage.
	item.worn_fit = Vector2(item.durability,item.slip_durability)
	return true

# Wear a prepared piece and settle.
func commit_binding(slot: StringName, item: Binding) -> bool:
	if not _wear_new(slot, item):
		return false
	# Controlled fittings publish the final locked assembly without exposing an empty slot.
	if blocked_by_chastity(slot):
		binding_at(Binding.CHASTITY).has_lock = true
	if item.trait_of("plug_socket"):
		_wear_new(Binding.PLUG_CORE, Binding.new(Binding.Kind.PLUG_CORE))
	settle_equipment()
	binding_equipped.emit(item)
	binding_notice.emit(slot, item, &"equipped")
	return true

# Place a piece without settling, for loads and whole sets: call settle_equipment() afterwards.
func install_binding(slot: StringName, item: Binding, restoring := false) -> bool:
	if not K9.accepts(self, slot, item, restoring): return false
	if miracle_rank >= 2 and item.kind != Binding.Kind.GARTER and not restoring: return false
	if item.kind == Binding.Kind.ANKLE_STOCKS and (slot != &"ankle" or is_worn(Binding.SUIT_FRONT)): return false
	if slot == Binding.SUIT_FRONT and wearing_stocks: return false
	if (slot in Binding.ChastityGear.covered) != (item.kind == Binding.Kind.CHASTITY_BELT): return false
	var tape := item.trait_of("tape") > 0
	var ring := item.trait_of("nipple_ring") > 0
	var tie := item.trait_of("plain_tie")
	if tape != (slot in Binding.TAPE_SLOTS) or (tape and item.kind != default_kind(slot)): return false
	item.upper_band = slot == &"armbinder_upper_band"
	if (slot == Binding.PLUG_CORE) != (item.kind == Binding.Kind.PLUG_CORE): return false
	if slot == Binding.PLUG_CORE:
		var plug := binding_at(&"mouth")
		if not plug or plug.trait_of("plug_socket") == 0 or item.has_lock or is_worn(slot): return false
	if slot == &"mouth" and is_worn(Binding.PLUG_CORE):
		erase_equipment(Binding.PLUG_CORE, &"detached")
	if (slot == Binding.MUZZLE) != (item.kind == Binding.Kind.MUZZLE): return false
	if slot == Binding.MUZZLE and (not has_harness_gag() or item.level != binding_at(&"mouth").level): return false
	if slot == &"mouth" and item.kind != Binding.Kind.HARNESS_GAG and is_worn(Binding.MUZZLE):
		erase_equipment(Binding.MUZZLE, &"detached")
	if (slot == Binding.INSERT) != (item.trait_of("insert_pulse") > 0): return false
	if slot == Binding.INSERT and is_worn(slot): return false
	if (slot == Binding.BEADS) != (item.trait_of("pull_out") > 0): return false
	if slot == Binding.BEADS and is_worn(slot): return false
	if (item.kind == Binding.Kind.WAND) != (slot == Binding.WAND): return false
	if slot == Binding.WAND and (item.level not in [3,4] or is_worn(slot) or not is_worn(&"thigh_root")): return false
	if (item.trait_of("egg_slot") > 0) != (slot in Binding.EGG_SLOTS): return false
	if slot in Binding.EGG_SLOTS and (is_worn(slot) or not Binding.EGG_SITES.has(item.egg_site)): return false
	if ring and (slot != &"nipples" or nipple_rings): return false
	if ring and is_worn(&"nipples"):
		_worn[&"nipples_outer"] = _worn[&"nipples"]
	item.is_chest_rope = Binding.is_chest_rope_at(slot, item.kind)
	if item.gear:
		for point in item.gear.covered:
			if is_worn(point):
				return false
		for point in item.gear.covered:
			_worn[point] = item
		if item.kind != Binding.Kind.CHASTITY_BELT: _set_active_gear(item, item.gear)
	else:
		var previous := binding_at(slot)
		_worn[slot] = item
		# Switching belt material replaces its effect. Fitting a ring only moves the belt.
		if previous and tie > 0 and active_gear.has(previous):
			_set_active_gear(previous, null)
		if slot == Binding.INSERT:
			var effect := Binding.SensitiveEquipment.new()
			effect.stimulated.assign([Binding.INSERT])
			effect.base_pleasure = item.pull_base()
			_set_active_gear(item,effect)
		elif slot == Binding.BEADS:
			var beads := Binding.SensitiveEquipment.new()
			beads.stimulated.assign([&"anus"])
			beads.base_pleasure = item.pull_base()
			_set_active_gear(item,beads)
		elif slot in LOCAL_BELT_SITES:
			_sync_local_belt(slot, item)
		elif slot in Binding.CHEST_SLOTS and (tie == 2 or (ring and item.trait_of("motor") == 0)):
			var chest := Binding.SensitiveEquipment.new()
			chest.base_pleasure = item.pull_base() if ring else chest.CHEST_BASE
			chest.stimulated.assign([&"nipples"])
			_set_active_gear(item, chest)
	return true

func can_add_lock(slot: StringName, custody_collar := false) -> bool:
	if miracle_rank >= 2: return false
	var item := binding_at(slot)
	if not item or item.trait_of("lockable") == 0 or item.locked_at(slot): return false
	return not covered_for_tools(slot) or (custody_collar and slot == &"neck" and item.shock != null)

func add_lock(slot: StringName, custody_collar := false) -> bool:
	if not can_add_lock(slot,custody_collar): return false
	var item := binding_at(slot)
	item.set_locked_at(slot, true)
	settle_equipment()
	binding_notice.emit(slot, item, &"locked")
	return true

func unlock(slot: StringName) -> bool:
	var item := binding_at(slot)
	if covered_by_suit(slot) or covered_by_tape(slot) or not item or not item.locked_at(slot):
		return false
	item.set_locked_at(slot, false)
	if item.family == Binding.Family.CUFF and item.trait_of("hand_fastening") == 0:
		return remove_binding(slot, &"unlocked_removed")
	settle_equipment()
	binding_notice.emit(slot, item, &"unlocked")
	return true

func open_zipper(slot: StringName) -> bool:
	var item := binding_at(slot)
	if covered_by_suit(slot) or not item or not item.can_unzip(slot):
		return false
	if item.kind == Binding.Kind.LATEX_SUIT:
		if not remove_binding(Binding.SUIT_FRONT, &""): return false
	else:
		item.zipper_open = true
		if is_worn(Binding.ZIPPERS[item.kind].blocker):
			settle_equipment(false)
		elif not remove_binding(slot, &""):
			return false
	# The hook reports the pull and its outcome together. Preserve the actual contact in the equipment event.
	binding_notice.emit(slot, item, &"unzipped")
	return true

func take_off(slot: StringName) -> bool:
	var worn := binding_at(slot)
	if worn and (worn.k9_spec == Binding.K9Catalog.PLUS or (worn.kind == Binding.Kind.K9_TAIL and hand_capacity == 0)): return false
	if slot == Binding.INSERT and covered_for_tools(slot): return false
	if slot == Binding.BEADS: return pull_beads(100.0)
	if slot in [Binding.WAND, Binding.PLUG_CORE]: return false
	var item := binding_at(slot)
	if item and item.trait_of("jacket") > 0: return false
	if item and item.trait_of("prayer_sleeve") > 0 and not can_unhook_bag(): return false
	if covered_by_suit(slot) or covered_by_tape(slot) or not item or item.trait_of("tape") > 0 or slot in Binding.SUIT_ZIPS or item.has_lock or egg_blocked(slot):
		return false
	return remove_binding(slot, &"untied" if item.family == Binding.Family.ROPE or item.trait_of("plain_tie") > 0 else &"removed")

func remove_binding(slot: StringName, event := &"removed") -> bool:
	if not _release_layer(slot, event):
		return false
	settle_equipment()
	return true

# Replacements and console resets erase the full assembly. Gameplay removes one layer.
func _release_layer(slot: StringName, event: StringName) -> bool:
	if slot != Binding.JACKET_WRIST or not wearing_prayer_sleeve():
		return erase_equipment(slot, event)
	var bag := binding_at(slot)
	var inner: Binding = bag.liner
	if not inner:
		# An unopened liner shares the original fitting but takes no damage from the bag.
		inner = Binding.new(Binding.Kind.ARMBINDER, bag._practice_level)
		inner.worn_fit = bag.worn_fit
		inner.durability = bag.worn_fit.x
		inner.slip_durability = bag.worn_fit.y
		inner.max_durability = maxf(inner.max_durability, inner.durability)
		inner.slip_max_durability = maxf(inner.slip_max_durability, inner.slip_durability)
	bag.liner = null
	_clear_sleeve_bands(bag)
	_worn[slot] = inner
	_notice_unsettled(slot, bag, event)
	return true

func _clear_sleeve_bands(item: Binding) -> void:
	for band in BAND_SITES:
		_worn.erase(band)
	item.reinforcements.clear()

# Strip a whole assembly without settling: call settle_equipment() afterwards.
func erase_equipment(slot: StringName, event := &"removed", removed_set := false) -> bool:
	var item := binding_at(slot)
	if not item:
		return false
	if slot in BAND_SITES:
		var sleeve := binding_at(&"armbinder")
		if sleeve:
			sleeve.reinforcements.erase(item)
	var sleeve_piece := item.trait_of("sleeve") > 0
	if sleeve_piece or item.kind == Binding.Kind.SHOULDER_STRAP:
		for shoulder in SHOULDERS:
			_worn.erase(shoulder)
		if sleeve_piece:
			_clear_sleeve_bands(item)
			_worn.erase(slot)
			_move_shoulder_ropes(false)
	else:
		_set_active_gear(item, null)
		if item.gear:
			for point in item.gear.covered:
				_worn.erase(point)
		else:
			_worn.erase(slot)
	if slot == &"mouth" and is_worn(Binding.PLUG_CORE):
		erase_equipment(Binding.PLUG_CORE, &"detached")
	if slot == &"mouth" and is_worn(Binding.MUZZLE):
		erase_equipment(Binding.MUZZLE, &"detached")
	if slot == &"thigh_root" and is_worn(Binding.WAND) and event != &"":
		erase_equipment(Binding.WAND, &"detached")
	if item.trait_of("nipple_ring") > 0 and is_worn(&"nipples_outer"):
		_worn[&"nipples"] = _worn[&"nipples_outer"]
		_worn.erase(&"nipples_outer")
	if (event != &"" or removed_set) and hook_anchor(slot,item):
		var linked := binding_at(Binding.BEADS)
		if linked and linked.kind == Binding.Kind.ANAL_HOOK:
			linked.durability *= 0.5
	if event != &"":
		_notice_unsettled(slot, item, event)
	if slot == &"armbinder_upper_band":
		var pending := binding_at(&"armbinder")
		if pending and pending.zipper_open:
			erase_equipment(&"armbinder", event if event == &"" else &"detached")
	return true

func occupied_neighbors(slot: StringName, method := Binding.Method.STRUGGLE) -> Array[StringName]:
	var result: Array[StringName] = []
	if wearing_jacket() and slot in [Binding.JACKET_WRIST, Binding.JACKET_UPPER]: return result
	if covered_by_tape(slot): return result
	if method == Binding.Method.STRUGGLE and is_worn(&"armbinder") and not K9.front(self):
		if slot == &"armbinder":
			for point in ARM_COVERAGE + BAND_SITES.keys():
				if is_worn(point) and not covered_by_tape(point):
					result.append(point)
			return result
		if slot in ARM_COVERAGE or slot in BAND_SITES:
			result.append(&"armbinder")
	if slot == &"footwear":
		for point: StringName in FOOT_POINTS:
			if is_worn(point):
				result.append(point)
		return result
	if slot in FOOT_POINTS and is_worn(&"footwear"):
		result.append(&"footwear")
	for chain: Array in LIMBS:
		var site: StringName = &"wrist" if slot == Upper.WRIST_SLOT else BAND_SITES.get(slot, slot)
		if slot in Binding.TAPE_SLOTS: site = &"palm"
		var index := chain.find(site)
		if index < 0:
			continue
		for i in range(maxi(0, index - 2), mini(chain.size(), index + 3)):
			# Count a palm-and-finger wrap once. Parallel wraps never wear each other.
			if covered_by_tape(chain[i]):
				if chain[i] == &"palm" and slot not in Binding.TAPE_SLOTS:
					for point in Binding.TAPE_SLOTS:
						if is_worn(point) and not covered_by_tape(point): result.append(point)
				continue
			# Two layers at the wrist occupy a single position in the chain.
			var neighbor: StringName = Upper.WRIST_SLOT if chain[i] == &"wrist" and is_worn(Upper.WRIST_SLOT) else chain[i]
			if neighbor != slot and is_worn(neighbor) and binding_at(neighbor).kind != Binding.Kind.GARTER:
				result.append(neighbor)
			for band in BAND_SITES:
				if band != slot and is_worn(band) and BAND_SITES[band] == chain[i]:
					result.append(band)
		break
	return result

func _escape_divisor(adjacent: Array[StringName]) -> int:
	# The outer sleeve costs one extra even when it is the only neighbor.
	if &"armbinder" in adjacent:
		return maxi(adjacent.size() - 1, 1) + 1
	return maxi(adjacent.size(), 1)

func struggle_power() -> float:
	return 1.5 if get_parent().build.points.x >= 10 else 1.0

func _struggle_factor(target: Binding) -> float:
	var power := struggle_power()
	if target.hook_assisted: power *= 2.0
	if target.trait_of("jacket") > 0 and jacket_wrist() and jacket_upper(): power *= 0.5
	if target.trait_of("under_muzzle") > 0: power *= muzzle_factor()
	if target.has_lock:
		return 0.5 * power if target.family == Binding.Family.LEATHER else power
	return power

func resolve_escape(slot: StringName, method: Binding.Method, strength_at: Callable, dexterity_at: Callable, round_result: Balance, slip_grade: Slip.Grade) -> bool:
	var target := binding_at(slot)
	var dexterity: int = dexterity_at.call(slot)
	if not target or not allows_active(target, method, dexterity) or (method == Binding.Method.SLIP and target.state(method) >= Binding.State.LOOSE):
		return false
	var adjacent := occupied_neighbors(slot, method)
	var divisor := _escape_divisor(adjacent)
	var limit := INF
	var loss: float
	if method == Binding.Method.STRUGGLE and round_result:
		limit = target.struggle_damage_limit(strength_at.call(slot))
		if limit <= 0.0:
			return false
		loss = (1.0-Terms.factor("tight")) * round_result.zone_damage(divisor) * _struggle_factor(target) * arm_struggle_factor(slot, strength_at)
		loss = minf(loss, minf(limit, target.max_durability))
		if loss <= 0.0:
			return true
		round_result.result_damage += loss
	elif method == Binding.Method.SLIP:
		slip_motion.emit()
		loss = Slip.damage_for(slip_grade, target, dexterity, divisor)
		if loss>0: loss *= 1.0-Terms.factor("grip")
		if slip_grade != Slip.Grade.CLEAN:
			if loss < 0.0:
				target.receive_escape_damage(loss, method, true)
				settle_equipment(false)
			return true
	else:
		return false
	var direct := loss * _direct_slip_factor(target) if method == Binding.Method.SLIP else loss
	_apply_escape_wear(slot, method, direct, loss, limit, adjacent, strength_at, dexterity_at, true)
	if method == Binding.Method.STRUGGLE and direct > 0.0:
		struggle_tension.emit(target, false)
	return true

# Returns the funded action time actually used, including a partial final tick.
func advance_loose_escape(slot: StringName, method: Binding.Method, strength_at: Callable, dexterity_at: Callable, seconds: float, oiled: bool, first_tick: bool) -> float:
	var target := binding_at(slot)
	var dexterity: int = dexterity_at.call(slot)
	if not target or seconds <= 0.0 or not allows_active(target, method, dexterity) or target.state(method) < Binding.State.LOOSE:
		return 0.0
	var adjacent := occupied_neighbors(slot, method)
	var struggle := method == Binding.Method.STRUGGLE
	var attribute: int = strength_at.call(slot) if struggle else target.action_dexterity(dexterity)
	var limit := target.struggle_damage_limit(attribute) if struggle else INF
	var direct_factor := 1.0
	var rate := target.base_effort(attribute) / _escape_divisor(adjacent) * (1.0-Terms.factor("tight" if struggle else "grip"))
	if struggle:
		rate *= Balance.strength_factor(attribute) * _struggle_factor(target) * arm_struggle_factor(slot, strength_at)
		if rate <= 0.0:
			return seconds
	else:
		direct_factor = (2.0 if oiled else 1.0) * _direct_slip_factor(target)
		rate *= direct_factor
	var remaining := target.remaining_for(method)
	var cap := minf(remaining, limit) if struggle else target.slip_room()
	if struggle and is_inf(limit) and target.trait_of("slip_track") > 0 and target.slip_floor_ratio() <= 0.0 and upper_slip_factor(target) > 0.0:
		cap = minf(cap, target.slip_max_durability * Binding.STRUGGLE_SCALE)
	# Integrate rate * (0.5 + progress) * (1 + bonus * progress) up to the
	# removal or lock limit, so both damage and stamina are frame independent.
	if target.k9_spec == Binding.K9Catalog.PLUS: cap = minf(cap, maxf(0.0, remaining - Binding.K9Plus.FLOOR))
	var initial := target.initial_for(method)
	var headroom := 1.5 * initial - remaining
	var bonus := 0.0 if struggle else Binding.SLIP_PROGRESS_BONUS
	var factor := 1.0 if struggle else target.slip_damage_factor()
	var slope := 1.0 - 0.5 * bonus
	var end_factor := factor + bonus * cap / initial
	var until_cap := initial / (rate * slope) * log(1.0 + slope * cap / (headroom * end_factor))
	var used := minf(seconds, until_cap)
	var damage := cap
	if used < until_cap:
		var growth := exp(rate * slope * used / initial) - 1.0
		damage = headroom * factor * growth / (slope - bonus * headroom * growth / initial)
	if not struggle and first_tick and damage > 0.0: slip_motion.emit()
	if oiled and first_tick and damage > 0.0:
		target.oiled_slips -= 1
	_apply_escape_wear(slot, method, damage, damage / direct_factor, limit, adjacent, strength_at, dexterity_at, false)
	if struggle and damage > 0.0:
		struggle_tension.emit(target, not first_tick)
	return used

func _released_by(item: Binding, method: Binding.Method) -> bool:
	# Oil may exhaust the slip track while both shoulders still hold the rope.
	if upper_slip_factor(item) == 0.0:
		return method == Binding.Method.STRUGGLE and item.durability <= 0.0
	return item.released_by(method)

func _apply_escape_wear(slot: StringName, method: Binding.Method, damage: float, linked_damage: float, limit: float, adjacent: Array[StringName], strength_at: Callable, dexterity_at: Callable, apply_oil: bool) -> void:
	var target := binding_at(slot)
	var spread := linked_damage / maxi(adjacent.size(), 1) if method == Binding.Method.STRUGGLE else linked_damage
	# Snapshot each neighbor's reach before removal can change hand restrictions.
	var affected: Array[StringName] = []
	for neighbor in adjacent:
		if not covered_by_suit(neighbor) and binding_at(neighbor).allows(method, dexterity_at.call(neighbor)):
			affected.append(neighbor)
	var hook = target.assist_hook
	# Struggle erodes the cap even when the fit is already loose. Slip reduces current wear.
	var cap_damage := method == Binding.Method.STRUGGLE and not target.leaking
	var before := target.max_durability if cap_damage else target.remaining_for(method)
	target.receive_escape_damage(damage, method, apply_oil)
	var dealt := before - (target.max_durability if cap_damage else target.remaining_for(method))
	var brace: Node2D
	if dealt > 0.0 and Terms.rank("brace_noise"):
		brace = hook if method == Binding.Method.SLIP else get_parent().corner_support(slot)
	if method == Binding.Method.SLIP and dealt > 0.0 and Terms.rank("retighten"):
		# Never undo the initial loose fit, tool damage or a different piece's progress.
		_slip_start = maxf(before, _slip_start) if _last_slip == target else before
		_last_slip = target
	_anchor_damage(slot,target,dealt)
	var removed := is_inf(limit) and _released_by(target, method)
	var event := &"slipped" if method == Binding.Method.SLIP else &"escaped"
	if removed:
		_release_layer(slot, event)
	for neighbor in affected:
		var item := binding_at(neighbor)
		if not item:
			continue
		var neighbor_limit := item.struggle_damage_limit(strength_at.call(neighbor)) if method == Binding.Method.STRUGGLE and item.has_lock else INF
		var received := spread * upper_slip_factor(item) if method == Binding.Method.SLIP else minf(spread, neighbor_limit)
		if received <= 0.0:
			continue
		var prior := item.max_durability if cap_damage else item.remaining_for(method)
		item.receive_escape_damage(received, method, false)
		_anchor_damage(neighbor,item,prior - (item.max_durability if cap_damage else item.remaining_for(method)))
		if is_inf(neighbor_limit) and _released_by(item, method):
			_release_layer(neighbor, event)
			removed = true
	settle_equipment(removed)
	# Resolve the whole action before a broken hook can interrupt its owner.
	if is_instance_valid(hook) and dealt > 0.0:
		if hook.spend(get_parent(), dealt * (0.4 if method == Binding.Method.STRUGGLE else 0.3)): return
	if is_instance_valid(brace):
		get_parent().rattle_support(brace, method == Binding.Method.SLIP)

func apply_tool(slot: StringName, method: Binding.Method, fraction: float, reach_anywhere := false) -> void:
	if suit_hand(slot):
		slot = Binding.SUIT_FRONT
	elif sealed_suit and slot == Binding.SUIT_FRONT:
		return
	var binding := binding_at(slot)
	if covered_by_suit(slot) or covered_by_tape(slot) or (not reach_anywhere and covered_by_armbinder(slot)) or method not in [Binding.Method.CUT, Binding.Method.OIL] or not binding or not binding.allows(method):
		return
	var cut := method == Binding.Method.CUT
	var before := binding.max_durability if cut else binding.slip_max_durability
	var broken := binding.apply_tool(method, fraction)
	# A damaged component disqualifies the complete set even if removed first.
	if cut and binding.was_cut:
		if binding.upper_rope:
			for piece in _worn.values():
				if piece.upper_rope==binding.upper_rope: piece.was_cut = true
		elif slot in Binding.TAPE_HANDS:
			for point in Binding.TAPE_HANDS:
				if is_worn(point): binding_at(point).was_cut = true
		elif (slot in BAND_SITES or slot in SHOULDERS) and is_worn(Binding.JACKET_WRIST):
			binding_at(Binding.JACKET_WRIST).was_cut = true
	_anchor_damage(slot,binding,before - (binding.max_durability if cut else binding.slip_max_durability))
	var removed := broken and (cut or upper_slip_factor(binding) > 0.0) and _release_layer(slot, &"severed" if cut else &"slipped")
	if not removed:
		binding_notice.emit(slot, binding, &"cut" if cut else &"oiled")
	settle_equipment(removed)

func _ankles_drawn_together() -> bool:
	if is_worn(Binding.SUIT_FRONT): return true
	var ankle := binding_at(&"ankle")
	if not ankle or ankle.kind == Binding.Kind.SHORT_ANKLE_SHACKLES:
		return false
	return ankle.kind != Binding.Kind.LEATHER_ANKLE_CUFFS or ankle.durability > ankle.initial_for(Binding.Method.STRUGGLE)

func slip_checkpoint() -> Dictionary:
	if not _last_slip: return {}
	var slot = _worn.find_key(_last_slip)
	if slot == null: return {}
	if _last_slip.gear: slot = _last_slip.gear.covered[0]
	return {"slot":slot,"start":_slip_start}

func restore_slip_checkpoint(data: Dictionary) -> void:
	_last_slip = binding_at(data.slot) if data else null
	_slip_start = data.get("start",0.0)

func retighten_one() -> void:
	if miracle_rank: return
	if not Terms.old_run():
		var target := _last_slip
		if not target or _worn.find_key(target) == null: return
		var initial := target.initial_for(Binding.Method.SLIP)
		var ceiling := minf(initial, minf(target.slip_max_durability, _slip_start))
		var remaining := target.state_ratio(Binding.Method.SLIP) * initial
		var regain := minf(initial * 0.05, ceiling - remaining)
		if regain <= 0.000001 or not Terms.use("retighten"): return
		target.receive_escape_damage(target.slip_durability - remaining - regain, Binding.Method.SLIP, true)
		settle_equipment(false)
		return
	for item: Binding in _worn.values():
		if item.trait_of("accessory") > 0 or item.durability>=item.max_durability or item.durability<=0: continue
		if not Terms.use("retighten"): return
		item.durability=minf(item.max_durability,item.durability+item.max_durability*.05)
		settle_equipment(false)
		return

# 脱件通知在收尾之前发出：感应项圈这类听众此时收紧别的件，汇总要留给外层那次收尾，不能算在自己头上。
var _unsettled := false

func _notice_unsettled(slot: StringName, item: Binding, event: StringName) -> void:
	if item.tamper_tag and event in [&"severed", &"escaped"]:
		_broken_tag = true
	var outer := _unsettled
	_unsettled = true
	binding_notice.emit(slot, item, event)
	_unsettled = outer

# The only way to finish a change to worn gear: recompute, then tell listeners.
# Wearing, removing, locking and restyling are structural. Pass false for wear that
# only moved durability: it stays a durability_changed unless a cached value moved.
func settle_equipment(structural := true) -> void:
	if _unsettled and not structural:
		durability_changed.emit()
		return
	var before := [] if structural else _summary()
	# Only ankle tension changes the movement projection without adding or removing gear.
	if structural or _ankles_together != (not miracle_rank and _ankles_drawn_together()):
		_recompute_equipment()
	else:
		_rebuild_effects()
	if structural or _summary() != before: equipment_changed.emit()
	# Kept after equipment_changed: the inspector's live meter and the bead view only follow this one.
	if not structural: durability_changed.emit()
	# One hit may break several adjacent pieces, but only one patrol receives it.
	if _broken_tag:
		_broken_tag = false
		tamper_broken.emit()

# Fit a whole set as one change. Every piece still settles as it goes on, because the
# next pick reads coverage and restrictions left by the one before; only signals wait.
func dress(outfit: Callable, fit_scale := 1.0) -> void:
	set_block_signals(true)
	_outfit_fit_scale = fit_scale
	outfit.call()
	_outfit_fit_scale = 1.0
	set_block_signals(false)
	settle_equipment()

# Dispatch padlocks skip add_lock()'s reach and notice rules. A kind without a lock ignores them.
func padlock(items: Array[Binding]) -> void:
	for item in items: item.has_lock = true
	settle_equipment()

# A hook only marks the piece it pulls. The caller settles once it is fully attached or gone.
func set_assist_hook(item: Binding, hook: Node2D) -> void:
	item.assist_hook = hook

# Straight binding accepts all existing rear rope sites, including partial sets.
func straighten_upper_rope() -> void:
	upper_rope.back = Upper.Back.STRAIGHT
	settle_equipment()

# Wear can change ankle posture and active effects. Structural changes always notify.
func _summary() -> Array:
	return [_ankles_together, active_effects.duplicate()]

func _recompute_equipment() -> void:
	var hook := binding_at(Binding.BEADS)
	if hook and hook.kind == Binding.Kind.ANAL_HOOK:
		var effect := active_gear[hook]
		var interval := 2.0 if has_hook_anchor() else 3.0
		if effect.stamina_interval != interval:
			effect.spent *= interval / effect.stamina_interval
			effect.stamina_interval = interval
	var plug := binding_at(&"mouth")
	if plug and plug.trait_of("plug_socket"): plug.plug_open = not is_worn(Binding.PLUG_CORE)
	# Check the final pair once, after a whole-set swap or a load in any slot order.
	var chest_slot := chest_belt_slot()
	var chest := binding_at(chest_slot)
	if chest and chest.is_chest_rope and not Binding.chest_rope_supported(_worn):
		erase_equipment(chest_slot, &"detached")
	var blindfold := binding_at(&"eyes")
	_blinded = blindfold.level if blindfold else 0
	var suited := is_worn(Binding.SUIT_FRONT)
	var thigh := suited
	var calf := suited
	var upper_arm := suited or is_worn(&"armbinder")
	var forearm := upper_arm
	upper_arm = upper_arm or jacket_upper()
	_hands_bound = upper_arm
	restraint_count = 0
	leg_pieces = int(suited)
	worn_restraints = 0
	upper_rope = null
	upper_back_method = Contact.JACKET if wearing_jacket() else -1
	if wearing_prayer_sleeve(): upper_back_method = Upper.Back.PRAYER
	var bag := wearing_prayer_bag()
	# Rebuild after fitting, moving a rope between layers, removal or load.
	# A multi-site piece owns a single timer and the contact query covers all its sites.
	_rope_sites.clear()
	_has_wet_ropes = false
	for point in _worn:
		var item := _worn[point]
		if item.family == Binding.Family.ROPE and (not item.gear or point == item.gear.covered[0]):
			_rope_sites[point] = item
			_has_wet_ropes = _has_wet_ropes or item.wet_left > 0.0
		if item.kind == Binding.Kind.SHOULDER_STRAP: item.bag_strap = bag
		if item.upper_rope:
			upper_rope = item.upper_rope
			if point in Upper.BACK_SLOTS:
				upper_back_method = upper_rope.back
		if item.kind == Binding.Kind.GARTER: continue
		if item.trait_of("accessory") == 0:
			restraint_count += coverage_count(point)
			# Walking counts actual pieces, not the number of body sites they cover.
			if point != Binding.PLUG_CORE and (not item.gear or point == item.gear.covered[0]):
				worn_restraints += 1
				if _slot_parents[point] in [&"thigh",&"calf",&"foot"]: leg_pieces += 1
		match _slot_parents[point]:
			&"thigh": thigh = true
			&"calf": calf = true
			&"upper_arm": upper_arm = true
			&"forearm": forearm = true
			&"hand": _hands_bound = true
	var ankle := binding_at(&"ankle")
	var cuffed := ankle != null and ankle.trait_of("hobbles") > 0
	_ankles_together = _ankles_drawn_together()
	impairment_sources = int(thigh) + int(calf or cuffed) + int(upper_arm) + int(forearm)
	forefoot_binding_count = 2 if sealed_suit else int(is_worn(&"sole")) + int(is_worn(&"toes"))
	_feet_bound = _ankles_together or forefoot_binding_count > 0
	hand_capacity = Binding.hand_capacity(_worn)
	# A separate wrap limits both contact sites but still permits a shared grip.
	palm_finger_count = 2 if Binding.has_separate_tape(_worn) else 2 - hand_capacity
	arm_impairment = 2 if forearm else int(upper_arm)
	_arm_bound = arm_impairment
	if _hands_bound:
		_arm_bound = 3 if forearm else 2
	# 3 级是腿脚全缚：脚被绑且大腿、小腿都有拘束。
	_leg_bound = 3 if _feet_bound and thigh and calf else (2 if calf or cuffed else int(thigh))
	# Keep the worn items and durability intact. Recompute the same projection at expiry.
	if miracle_rank:
		restraint_count = 0
		worn_restraints = 0
		_blinded = 0
		upper_back_method = -1
		_arm_bound = 0
		arm_impairment = 0
		_leg_bound = 0
		impairment_sources = 0
		leg_pieces = 0
		forefoot_binding_count = 0
		hand_capacity = 2
		palm_finger_count = 0
		_ankles_together = false
		_hands_bound = false
		_feet_bound = false
	_rebuild_effects()

# 全身谓词，与单件的 item.trait_of() 同样写法；名称登记在 restraint_traits.gd 的 BODY_NAMES，写字面量。
# 没登记的名字落到 _ 分支报错并返回 0；登记表与各分支须一致，由 verify_restraints.gd 判红。
func trait_of(id: String) -> int:
	match id:
		"arm_bound": return _arm_bound
		"leg_bound": return _leg_bound
		"hands_bound": return int(_hands_bound)
		"feet_bound": return int(_feet_bound)
		"ankles_together": return int(_ankles_together)
		"blinded": return _blinded
		"mouth_bound":
			var gag := effective_gag()
			return gag.trait_of("mouth_bound") if gag else 0
		"voice_strain":
			var gag := effective_gag()
			if not gag: return 0
			# 塞芯掉了的口栓按普通口球算，由单件 voice_strain 归零深喉表达。口套是另一件实物，加成留在这里。
			var cover := 8 if gag.kind == Binding.Kind.HARNESS_GAG and muzzle_state() < Binding.State.LOOSE else 0
			return gag.trait_of("voice_strain") + cover
		"breathless":
			if miracle_rank: return 0
			var gag := binding_at(&"mouth")
			return int(sealed_suit or muzzle_state() < Binding.State.LOOSE or (gag != null and (gag.trait_of("deep_gag") > 0 or gag.kind == Binding.Kind.CLOTH_WAD)))
		"neck_pressure":
			var neck := effective_binding_at(&"neck")
			return Binding.COLLAR_PRESSURE[neck.state()] if neck and neck.family == Binding.Family.COLLAR else 0
		_:
			push_error("Unknown body trait: " + id)
			return 0

func impairment_at(point: StringName) -> int:
	match contact_profile(point):
		&"upper_arm", &"forearm", &"hand", &"shoulder_left", &"shoulder_right": return trait_of("arm_bound")
		&"thigh", &"calf", &"foot": return trait_of("leg_bound")
	return 0

func movement_penalty(walking: bool) -> int:
	var foot_penalty := 0
	if trait_of("feet_bound") > 0:
		foot_penalty = 3 if walking else 2
	var legs := trait_of("leg_bound")
	return maxi(mini(legs, 2), foot_penalty) + int(legs == 3)

func _rebuild_effects() -> void:
	active_effects.clear()
	if miracle_rank: return
	if trait_of("neck_pressure") > 0: active_effects.append(Status.Id.NECK_PRESSURE)
	if nipple_rings: active_effects.append(Status.Id.TINGLE)
	if trait_of("blinded") > 0:
		active_effects.append(Status.Id.BLINDFOLD)
	if trait_of("mouth_bound") > 0:
		active_effects.append(Status.Id.GAG)
		active_effects.append(Status.Id.INTERFERENCE)
		if trait_of("breathless") > 0: active_effects.append(Status.Id.BREATHLESS)
	var legs := trait_of("leg_bound")
	if legs:
		active_effects.append(Status.Id.LEG_HIGH if legs >= 2 else Status.Id.LEG_LOW)
	if trait_of("ankles_together") > 0:
		active_effects.append(Status.Id.ANKLE)
	for slot in ForefootEffects:
		if sealed_suit or is_worn(slot):
			active_effects.append(ForefootEffects[slot])
	if legs == 3:
		active_effects.append(Status.Id.LEGS_BOUND)
	if arm_impairment > 0:
		active_effects.append(Status.Id.ARM_HIGH if arm_impairment==2 else Status.Id.ARM_LOW)
	if is_worn(&"wrist") or is_worn(Upper.WRIST_SLOT) or (covered_for_tools(&"wrist") and (not wearing_jacket() or jacket_wrist() or is_worn(Binding.SUIT_FRONT))):
		active_effects.append(Status.Id.WRIST)
	if is_worn(&"palm") or covered_for_tools(&"palm"):
		active_effects.append(Status.Id.PALM)
	if is_worn(&"fingers") or covered_for_tools(&"fingers"):
		active_effects.append(Status.Id.FINGERS)
	if trait_of("arm_bound") == 3:
		active_effects.append(Status.Id.ARMS_BOUND)
