extends RefCounted
const K9Save = preload("res://mods/k9/save_codec.gd")

const Terms := preload("res://factory/terms.gd")

const Progress := preload("res://player/escape_progress.gd")
const Turret := preload("res://factory/restraint_turret.gd")
const Alert := preload("res://factory/alert_rules.gd")
const Security := preload("res://factory/security.gd")
const BuildMode := preload("res://factory/build_mode.gd")
const Routes := preload("res://factory/patrol_routes.gd")
static var last_error := ""

const Binding := preload("res://player/restraint.gd")
const Items := preload("res://factory/save_items.gd")
const Inventory := preload("res://player/inventory.gd")
const Upper := Binding.Upper
const PickTrial := preload("res://factory/lockpick_trial.gd")
const Arm := preload("res://factory/capture_arm.gd")
const LineTraps := preload("res://factory/line_traps.gd")
const PULL := preload("res://player/balance_struggle.gd").SAVE_FIELDS
const BEAD_PULL := ["bead_steps","bead_effort","bead_chain","bead_elapsed"]
const SLIDE := ["dexterity","lead","held","phase","pose","origin","return_to","released_in_margin","reset_required",
	"feedback","last_grade","displayed_durability","exhausted","_zone_stage","green","safe","dwell","hold_factor","_base_hold"]

const VERSION := 2
const SKILL_REVISION := 2
const CHEST_REVISION := 2
const DURABILITY_REVISION := 3
const BINDING_REVISION := DURABILITY_REVISION
const COUNT := 24
const MAGIC := "MGSV"
const PENDING := &"pending_run"
const DEBUG_MAP := "res://pixel_top/debug_factory.tscn"

static func path(slot: int) -> String:
	return Progress.profile_prefix + "run_%d.sav" % slot

static func _hash(data: PackedByteArray) -> PackedByteArray:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(data)
	return ctx.finish()

# Version 1 keys consumed unconditionally when reconstructing a scene.
const REQUIRED := {
	"build":["points","sensitivity","spells"],
	"actor":["position","heading","posture","bed","values","effects","wear","balance","cooldowns","rng"],
	"items":["held","pockets","selected","ground","sites","records"],
	"world":["boxes","doors","springs","vents","total","traps","spent","previous","closing"],
	"shift":["alert","timers","rng","loadout","visitor","dispatch","passages","safes","units"],
	"survey":["rows","bounds","restored","known","sensed","order"]
}

static func _has_target(wear: Dictionary, slot: StringName) -> bool:
	if slot == Binding.SUIT_BACK: return wear.has(Binding.SUIT_FRONT)
	if wear.has(slot): return true
	# Multi-slot items are stored once at their primary slot.
	for row in wear.values():
		var gear = Binding.TYPES[row.kind].get("gear")
		if gear and slot in gear.covered: return true
	return false

static func _valid_single_track(row: Dictionary, detached := false) -> bool:
	if row.get("has_lock") != false or row.get("dildo_gag") != false: return false
	if row.get("slip_max_durability") != 0.0 or row.get("slip_durability") != 0.0 or row.get("oiled_slips") != 0: return false
	if not row.get("durability") is float or not row.get("max_durability") is float: return false
	if not is_finite(row.durability) or not is_finite(row.max_durability): return false
	return row.durability <= row.max_durability and (row.durability > 0.0 or (detached and row.durability == 0.0))

static func _valid_tape(point: StringName, row: Dictionary, detached: bool) -> bool:
	if point not in Binding.TAPE_SLOTS or row.get("kind") != Binding.kind_for(point): return false
	# Save rows store an optional level override. Tape always uses its template.
	if row.get("level") != 0 or row.get("advanced") != false or row.get("navy") != false: return false
	return _valid_single_track(row,detached)

static func chest_rope_slot(rows: Dictionary) -> StringName:
	for point: StringName in Binding.CHEST_SLOTS:
		if rows.has(point) and Binding.is_chest_rope_at(point,rows[point].kind): return point
	return &""

static func _valid_chest(rows: Dictionary) -> bool:
	var point := chest_rope_slot(rows)
	if point == &"": return true
	if not Binding.chest_rope_supported(rows) or not _valid_single_track(rows[point]): return false
	if point == &"nipples": return not rows.has(&"nipples_outer")
	return rows.get(&"nipples",{}).get("kind") in Binding.RINGS

static func chest_rope_trial(trial: Dictionary, chest: StringName) -> bool:
	if trial.slot not in Binding.CHEST_SLOTS: return false
	if trial.has("removed"): return Binding.is_chest_rope_at(trial.slot,trial.removed.kind)
	return trial.slot == chest

# Only survivors are saved. A partially removed pair must not regrow on load.
static func _valid_bindings(section: Dictionary, rows: Variant, detached := false) -> bool:
	if not rows is Dictionary: return false
	if Binding.has_separate_tape(rows) and Binding.PALM_AND_FINGERS.any(func(p): return rows.has(p)): return false
	var methods: Vector3i
	var slots := []
	if section.has("upper_rope"):
		if not section.upper_rope is Vector3i: return false
		methods = section.upper_rope
		if methods.x not in Upper.Front.values() or methods.y not in Upper.Back.values() or methods.z < 2 or methods.z > 4:
			return false
		slots = Upper.slots_for(methods.y, rows.has(&"armbinder"))
	var found := false
	for point in rows:
		var row = rows[point]
		if not row is Dictionary or not row.get("kind") is int: return false
		if row.has("wet_left"):
			if Binding.TYPES.get(row.kind,{}).get("family") != Binding.Family.ROPE: return false
			if not row.wet_left is float or not (row.wet_left > 0.0 and row.wet_left <= Binding.WET_SECONDS): return false
		if row.kind == Binding.Kind.ANKLE_STOCKS and (point != &"ankle" or rows.has(Binding.SUIT_FRONT)): return false
		if point == &"armbinder" and section.has("upper_rope") and methods.y != Binding.sleeve_back(row.kind): return false
		if row.has("liner"):
			var liner: Variant = row.liner
			if row.kind != Binding.Kind.PRAYER_ARMBINDER or not liner is Dictionary: return false
			if liner.get("kind") != Binding.Kind.ARMBINDER or liner.has("liner") or liner.has("wet_left") or liner.get("zipper_open",false): return false
			if not liner.get("level") is int or not liner.get("advanced") is bool or not liner.get("worn_fit") is Vector2: return false
			if not liner.get("has_lock") is bool or not liner.get("oiled_slips") is int: return false
			for field in ["durability","max_durability","slip_durability","slip_max_durability"]:
				if not liner.get(field) is float or not is_finite(liner[field]) or liner[field] < 0: return false
		if row.kind in Binding.PRAYER_BAGS and (point != &"armbinder" or row.get("zipper_open",false)): return false
		if row.kind == Binding.Kind.PRAYER_ARMBINDER:
			if section.has("upper_rope"): return false
			var band: Variant = rows.get(Binding.JACKET_UPPER)
			if rows.has(Binding.JACKET_UPPER) and (not band is Dictionary or band.get("kind") != Binding.Kind.REINFORCEMENT_BELT): return false
			for inner in Alert.Body.ARM_COVERAGE + Upper.INNER_SHOULDERS.values():
				if rows.has(inner): return false
		if row.kind == Binding.Kind.BELL_COLLAR and point != &"neck": return false
		if row.has("charm") or row.has("charm_elapsed"):
			if point != &"neck" or row.kind not in [Binding.Kind.COLLAR,Binding.Kind.BELL_COLLAR]: return false
			var grade := 4 if row.get("navy",false) else (3 if row.get("advanced",false) else 2)
			if not row.get("charm") is int or row.charm < 1 or row.charm > Binding.charm_limit(grade): return false
			if not row.get("charm_elapsed") is float or not (row.charm_elapsed >= 0 and row.charm_elapsed < 60): return false
		if row.kind in Binding.JACKET_PARTS:
			if point != (Binding.JACKET_WRIST if row.kind == Binding.Kind.JACKET else Binding.JACKET_UPPER): return false
			if row.get("level") != 0 or row.get("zipper_open",false) or section.has("upper_rope"): return false
			for other in [Binding.JACKET_UPPER, Binding.JACKET_WRIST]:
				if rows.has(other) and (not rows[other] is Dictionary or rows[other].get("kind") not in Binding.JACKET_PARTS): return false
			for blocked in Upper.SHOULDERS + [&"armbinder_wrist_band"]:
				if rows.has(blocked): return false
		if point in Binding.ChastityGear.covered or row.kind == Binding.Kind.CHASTITY_BELT:
			var sites: Array = Binding.ChastityGear.covered
			if point not in sites or row.kind != Binding.Kind.CHASTITY_BELT: return false
			if not detached and (point != sites[0] or rows.has(sites[1])): return false
		if point == Binding.BEADS or row.kind in Binding.PULL_KINDS:
			# Older saves used the template level (zero override) for medium.
			if row.get("level") != 0 and row.get("level") not in Binding.BEAD_SIZES: return false
			if point != Binding.BEADS or row.kind not in Binding.PULL_KINDS or row.get("has_lock",false): return false
			if row.get("max_durability") != 100.0 or not (row.get("durability",0) > 0 and row.durability <= 100.0): return false
		if row.kind == Binding.Kind.MOUTH_PLUG and (point != &"mouth" or row.get("dildo_gag", false)): return false
		if point == Binding.PLUG_CORE or row.kind == Binding.Kind.PLUG_CORE:
			if point != Binding.PLUG_CORE or row.kind != Binding.Kind.PLUG_CORE or row.get("has_lock",false) or row.get("dildo_gag",false): return false
			var plug = rows.get(&"mouth")
			if not detached and (not plug is Dictionary or plug.get("kind") != Binding.Kind.MOUTH_PLUG): return false
		if point == Binding.MUZZLE or row.kind == Binding.Kind.MUZZLE:
			if point != Binding.MUZZLE or row.kind != Binding.Kind.MUZZLE: return false
			var base = rows.get(&"mouth")
			if not detached and (not base is Dictionary or base.get("kind") != Binding.Kind.HARNESS_GAG): return false
			if row.get("navy",false) or row.get("level") != Binding.TYPES[Binding.Kind.HARNESS_GAG].level: return false
		if point == Binding.INSERT or row.kind == Binding.Kind.INSERT_WAND:
			if point != Binding.INSERT or row.kind != Binding.Kind.INSERT_WAND or row.get("level") != 0 or not row.get("motor") is Dictionary: return false
		if point == Binding.WAND or row.kind == Binding.Kind.WAND:
			if point != Binding.WAND or row.kind != Binding.Kind.WAND or not rows.has(&"thigh_root"): return false
			if row.get("level") not in [3,4] or not row.get("motor") is Dictionary: return false
		if row.kind == Binding.Kind.GARTER and (point != &"thigh_root" or row.get("has_lock",false)): return false
		if point in Binding.TAPE_SLOTS or row.get("kind") in Binding.TAPE_KINDS:
			if not point is StringName or not _valid_tape(point,row,detached): return false
			continue
		if row.has("leaking"):
			if point != Binding.SUIT_FRONT or row.kind != Binding.Kind.LATEX_SUIT_II or not row.leaking is bool or not row.leaking: return false
			var maximum: float = Binding.TYPES[row.kind].maximum
			if row.get("max_durability") != maximum or not row.get("durability") is float or not (row.durability >= 0.0 and row.durability <= maximum * Binding.FITTED_RATIO): return false
			if not detached and row.durability == 0.0: return false
		if point == Binding.SUIT_BACK: return false
		if point == Binding.SUIT_FRONT:
			if row.get("kind") == Binding.Kind.LATEX_SUIT_II and (row.has_lock or row.get("suit_locks",0) != 0): return false
			if row.get("kind") not in [Binding.Kind.LATEX_SUIT,Binding.Kind.LATEX_SUIT_II] or row.get("suit_locks", 0) not in [0,1,2,3]: return false
		if row.get("kind") != Binding.Kind.UPPER_ROPE:
			if point == Upper.WRIST_SLOT or point in Upper.INNER_SHOULDERS.values(): return false
			if point in Upper.SHOULDERS and section.has("upper_rope"):
				if not rows.has(&"armbinder") or row.kind != Binding.Kind.SHOULDER_STRAP: return false
			if point == &"wrist" and rows.has(Upper.WRIST_SLOT) and row.get("kind") != Binding.Kind.HANDCUFFS: return false
			continue
		if point not in slots or row.get("level") != methods.z or row.get("has_lock",false):
			return false
		found = true
	return found == section.has("upper_rope")

static func _can_restore(data: Dictionary) -> bool:
	if not data.get("preset",false) is bool: return false
	if data.has("vault_seed") and (not data.vault_seed is int or data.vault_seed < 0): return false
	var revision: Variant = data.get("binding_revision",1)
	if not revision is int or revision < 1 or revision > BINDING_REVISION: return false
	var primary: Variant = data.get("primary_family", Binding.Family.LEATHER)
	if not primary is int or primary not in [Binding.Family.LEATHER, Binding.Family.ROPE]:
		return false
	if not Terms.valid(data.get("terms",{})): return false
	var term_progress: Variant = data.get("term_progress",{})
	if not term_progress is Dictionary: return false
	for key in term_progress:
		if not key is String or not term_progress[key] is int or term_progress[key]<=0 or term_progress[key]>Terms.limit(key,data.get("terms",{})): return false
	var initial_alert: Variant = data.get("initial_alert", 0)
	if not initial_alert is int or initial_alert < 0 or initial_alert > 100: return false
	var opening := Alert.new()
	opening.value=initial_alert
	var chosen: Dictionary=data.get("terms",{})
	for key in chosen:
		if opening.unavailable(key,chosen[key],chosen): return false
	var seconds: Variant = data.get("run_seconds", 0.0)
	var custody_count: Variant = data.get("custody_count", 0)
	if not custody_count is int or custody_count < 0: return false
	if not seconds is float or not is_finite(seconds) or seconds < 0.0:
		return false
	for section in REQUIRED:
		if not data.get(section) is Dictionary or not data[section].has_all(REQUIRED[section]):
			return false
	if not data.shift.timers is Dictionary: return false
	if not data.shift.timers.get("_summon_for_custody", false) is bool: return false
	if not data.shift.timers.get("_missing_reported", false) is bool: return false
	var origin: Variant = data.shift.timers.get("_dispatch_origin")
	if origin != null and (not origin is Vector2 or not origin.is_finite()): return false
	var capsules = data.shift.get("capsules", [])
	if not capsules is Array: return false
	for shot in capsules:
		if not shot is Dictionary or not shot.get("start") is Vector2 or not shot.get("at") is Vector2: return false
		if not shot.start.is_finite() or not shot.at.is_finite(): return false
		if not shot.get("progress") is float or not (shot.progress >= 0.0 and shot.progress <= 1.0): return false
	var iron_sites = data.shift.get("iron_sites", [])
	if not iron_sites is Array or iron_sites.size() > Turret.IRON_LIMIT: return false
	if not iron_sites.is_empty():
		if not data.shift.get("turrets") is Array or data.shift.turrets.size() < iron_sites.size(): return false
		for at in iron_sites:
			if not at is Vector2 or not at.is_finite(): return false
	if data.shift.has("mount_indices"):
		var indices = data.shift.mount_indices
		if not indices is Array or not data.shift.get("turrets") is Array or indices.size() + iron_sites.size() != data.shift.turrets.size(): return false
		# Accept existing seven-mount saves without shifting active projectile targets.
		if indices.size() < Turret.BASE_COUNT or indices.size() > Turret.BASE_COUNT + 3: return false
		var used := {}
		for index in indices:
			if not index is int or index < 0 or index >= Turret.SITE_COUNT or used.has(index): return false
			used[index] = true
	if data.shift.has("turrets"):
		var alert := Alert.new()
		if not data.shift.alert is int or data.shift.alert < 0 or data.shift.alert > 100: return false
		alert.value = data.shift.alert
		if not data.shift.turrets is Array: return false
		for row in data.shift.turrets:
			if not Turret.valid_snapshot(row, alert.security_stage): return false
	if data.shift.has("security"):
		var security = data.shift.security
		if not security is Dictionary or not security.get("command") is int: return false
		if security.command < -1 or security.command >= Security.ACTIONS.size(): return false
		if not security.get("remaining") is float or not is_finite(security.remaining) or security.remaining < 0.0: return false
		if security.remaining > (Security.DURATIONS[security.command] if security.command >= 0 else 0): return false
	var a: Dictionary = data.actor
	if not a.effects is Dictionary: return false
	var count = a.effects.get("climax_count", 0)
	if not count is int or count < 0: return false
	if not preload("res://player/pleasure.gd").valid_tolerance(a.effects): return false
	if not _valid_bindings(a,a.wear) or not _valid_bindings(data.shift,data.shift.loadout):
		return false
	for rows in [a.wear, data.shift.loadout]:
		var sleeve = rows.get(&"armbinder", {}).get("kind")
		if sleeve == Binding.Kind.PRAYER_ARMBINDER and primary != Binding.Family.LEATHER: return false
		if sleeve == Binding.Kind.PRAYER_BAG and primary != Binding.Family.ROPE: return false
	if revision >= CHEST_REVISION and (not _valid_chest(a.wear) or not _valid_chest(data.shift.loadout)):
		return false
	var w: Dictionary = data.world
	if not Arm.valid_snapshots(w.get("arms",{})): return false
	var items: Dictionary = data.items
	if not data.prior is Array or not data.build.points is Vector3i or not data.build.sensitivity is Dictionary or not data.build.spells is Array:
		return false
	# Unversioned runs could spend all 30 points on extra slots. Restore trims their loadout.
	var skill_revision: Variant = data.build.get("skill_revision",0)
	if not skill_revision is int or skill_revision < 0 or skill_revision > SKILL_REVISION: return false
	var legacy_slots: bool = not data.build.has("skill_revision")
	if not preload("res://player/skills.gd").valid(data.build.get("skills",{}),data.build.get("extra_slots",0),legacy_slots): return false
	var spell_slots: Variant = data.build.get("extra_spell_slots",0)
	if not spell_slots is int or spell_slots < 0 or spell_slots > preload("res://player/escape_progress.gd").EXTRA_SPELL_CAP: return false
	var exchanged: Variant = data.build.get("exchanged", 0)
	if not exchanged is int or exchanged < 0 or exchanged > preload("res://player/talent_build.gd").EXCHANGE_CAP: return false
	if not a.cooldowns is Dictionary: return false
	const Miracle := preload("res://factory/miracle.gd")
	if not a.values is Dictionary: return false
	var light = a.values.get("starlight",0)
	var duration = a.values.get("miracle_time",0.0)
	var beam = a.values.get("finale_time",0.0)
	var axis = a.values.get("finale_axis",Vector2.UP)
	if not light is int or light < 0 or light > 100: return false
	# Earlier saves can have up to 15 seconds left. Restore clamps to the current duration.
	if not duration is float or not (duration >= 0 and duration <= Miracle.Skills.MIRACLE_SECONDS[3]): return false
	if not beam is float or not (beam >= 0 and beam <= Miracle.Beam+Miracle.Charge): return false
	if not axis is Vector2 or not axis.is_normalized(): return false
	if beam > 0 and (duration <= 0 or data.build.get("skills",{}).get(&"miracle",0) != 3): return false
	var rank: int = data.build.get("skills",{}).get(&"firearms",0)
	var firearm := preload("res://player/magic_firearm.gd")
	var rounds: Variant = a.cooldowns.get("rounds",0)
	if not rounds is int or rounds < 0: return false
	if rank:
		const Talents := preload("res://player/talent_build.gd")
		var spells := Talents.spells_from_paths(data.build.spells)
		if spells.size() != data.build.spells.size(): return false
		var used := Talents.slot_cost(spells)
		var total: int = data.build.points.z + spell_slots
		if skill_revision < SKILL_REVISION:
			# Older runs reserved all slots above three and always allowed one shot.
			var base := maxi(0,total - 3)
			if used > mini(3,total) or rounds > maxi(1,[0,base,base*2,base>>1][rank]): return false
		elif used > firearm.spell_limit(total) or rounds > firearm.capacity(rank,total-used): return false
	elif rounds: return false
	var burst: Variant = a.cooldowns.get("burst_index",0)
	if not burst is int or burst < 0 or burst >= firearm.SPRAY.size(): return false
	var reset: Variant = a.cooldowns.get("reset_left",0.0)
	if not reset is float or not is_finite(reset) or reset < 0 or not a.cooldowns.get("reloading",false) is bool: return false
	var bolts: Variant = data.shift.get("bolts",[])
	if not bolts is Array: return false
	for shot in bolts:
		if not shot is Dictionary or shot.get("gun_rank",0) not in [0,rank]: return false
	if not a.values is Dictionary: return false
	var orb_clock: Variant = a.values.get("orb_clock",0.0)
	if not orb_clock is float or not is_finite(orb_clock) or orb_clock < 0 or orb_clock >= 12.0 or not a.values.get("orb_ready",false) is bool: return false
	var timers: Variant = a.values.get("spell_cooldowns", {})
	if not timers is Dictionary: return false
	for key in timers:
		if not key is String or not timers[key] is float or not is_finite(timers[key]) or timers[key] <= 0: return false
	if not a.position is Vector2 or not a.position.is_finite() or not a.rng is Array or a.rng.size() != 3 or a.posture not in [0,1,2,3]:
		return false
	if not w.boxes is Array or w.boxes.is_empty() or not w.doors is Array or not w.springs is Array or not w.vents is Array:
		return false
	var rearm_timers = w.get("rearm",{})
	if not rearm_timers is Dictionary or not w.spent is Dictionary or not w.traps is Dictionary: return false
	for cell in rearm_timers:
		if not cell is Vector2i or not w.spent.has(cell) or not w.traps.has(cell): return false
		if not rearm_timers[cell] is float or not (rearm_timers[cell]>=0 and rearm_timers[cell]<=120): return false
	if not LineTraps.valid_snapshot(w.get("lines",{}),w.doors.size()): return false
	var stools = w.get("stools", [])
	if not stools is Array: return false
	for at in stools:
		if not at is Vector2 or not at.is_finite(): return false
	if a.has("seat"):
		if not a.seat is int or a.seat < 0 or a.seat >= stools.size() or not a.get("on_stool") is bool: return false
		if a.on_stool and (a.posture != 1 or a.bed or not a.position.is_equal_approx(stools[a.seat])): return false
	for door in w.doors:
		if not door is Dictionary or not door.has_all(["lock","open","offset"]):
			return false
	if not data.survey.rows is Array or not data.shift.units is Array or not items.records is Array:
		return false
	if not items.held is Array or items.held.size() != 4 or not items.pockets is Array:
		return false
	var pocket_count := Inventory.pocket_capacity(data.build.points.z)
	# Older runs always serialized two slots, including unused ones below rank 5.
	if items.pockets.size() != pocket_count and (items.pockets.size() != 2 or (pocket_count == 1 and items.pockets[1] != 0)):
		return false
	for row in items.records:
		if not row is Array or row.size() < 8: return false
		if row.size() <= 10: continue
		if not row[10] is Dictionary: return false
		if row[10].has("shard"):
			if row[10].shard not in [Items.Item.Rarity.UNCOMMON, Items.Item.Rarity.RARE]: return false
			if not row[3] is Array or row[1] != row[3].size()+1 or row[1] > Items.Item.SHARD_LIMIT: return false
			for id in row[3]:
				if not id is int or id < 1 or id > items.records.size(): return false
				var member = items.records[id-1]
				if not member is Array or member.size() <= 10 or not member[10] is Dictionary or member[10].get("shard") != row[10].shard or member[1] != 1: return false
		if row[10].has("relic") and row[10].relic not in [Items.Item.Relic.ORB, Items.Item.Relic.DAGGER]: return false
		if row[10].has("tool") and row[10].tool not in Progress.Pool.TOOLS: return false
	var thighs = items.get("thighs",[0,0])
	var garter = items.get("garter",0)
	if not thighs is Array or thighs.size() != 2 or not garter is int: return false
	var carried: Array = items.held + items.pockets + thighs + [garter]
	for id in carried:
		if not id is int or id < 0 or id > items.records.size(): return false
	var root: Dictionary = a.wear.get(&"thigh_root",{})
	if (garter > 0) != (root.get("kind") == Binding.Kind.GARTER): return false
	if garter:
		var record = items.records[garter-1]
		if not record is Array or record.size() <= 10 or not record[10] is Dictionary or not record[10].get("garter",false): return false
	var load_count: int = 2 - thighs.count(0)
	if load_count and root.is_empty() and not a.wear.has(&"mid_thigh") and not a.wear.has(&"above_knee"): return false
	var gains = root.get("storage_gains",[])
	if not gains is Array or gains.size() != (0 if garter or root.is_empty() else load_count): return false
	for gain in gains:
		if not gain is Vector4 or not gain.is_finite(): return false
	for id in thighs + [garter]:
		if not id: continue
		if carried.count(id) != 1: return false
		for drop in items.ground + items.sites:
			if id == drop[0]: return false
		for box in w.boxes:
			if id in box.loot: return false
	if Binding.has_separate_tape(a.wear) or a.wear.has(Binding.TAPE_OUTER):
		var capacity := Binding.hand_capacity(a.wear)
		if items.held[Inventory.Slot.RIGHT_HAND] or (capacity == 0 and items.held[Inventory.Slot.LEFT_HAND]): return false
	if items.has("knife_limit") and (not items.knife_limit is int or items.knife_limit < 1): return false
	if items.has("knives") and (items.has("knife") or not items.knives is Array): return false
	var knives := Items.knife_ids(items)
	var direct: bool = data.build.get("skills",{}).get(&"blade",0) >= 3
	if knives.size() > (1 if direct else preload("res://player/player.gd").MAX_MAGIC_KNIVES): return false
	for id in knives:
		if not id is int or id < 1 or id > items.records.size() or knives.count(id) != 1: return false
	var cargo := {}
	var collecting := {}
	var boss_found := false
	var destroyed = data.shift.get("destroyed",0)
	if not destroyed is int or destroyed < 0: return false
	var pulling := false
	if not preload("res://factory/field_inspection.gd").valid(data.shift): return false
	if data.shift.has("iron_support") and not preload("res://factory/iron_support.gd").valid(data.shift.iron_support,data.shift.units): return false
	var wait = data.shift.timers.get("special_wait",0.0)
	if not wait is float or not is_finite(wait) or wait < 0.0 or wait > 2.0: return false
	for unit in data.shift.units:
		if not unit is Dictionary or not Turret.valid_dazzle(unit) or not unit.get("cargo",[]) is Array: return false
		var memory = unit.get("retaliate_left",0.0)
		if not memory is float or not is_finite(memory) or memory < 0.0 or memory > 60.0 or not unit.get("decoy_checked",false) is bool: return false
		if not unit.get("direct_chase",false) is bool or (unit.get("direct_chase",false) and unit.get("provoked_chase")!=true): return false
		if unit.has("iron"):
			if boss_found or unit.kind != Turret.Kind.BOX or not preload("res://factory/iron.gd").valid_state(unit.iron,w.doors.size()): return false
			boss_found = true
			if unit.iron.has("grasp"):
				if not unit.iron.grasp is Dictionary or not Arm.valid_pull(unit.iron.grasp): return false
				for mount in w.get("arms",{}).values():
					if mount.phase == Arm.Phase.HOLD: return false
		if unit.has("special"):
			const Move := preload("res://factory/patrol_move.gd")
			if not Move.valid(unit.special,unit.get("kind") == Turret.Kind.DRONE,unit.has("iron")): return false
			if unit.special.phase == Move.Phase.PULL:
				if pulling: return false
				pulling = true
		var completed = unit.get("repair_count",0)
		if not completed is int or completed < 0: return false
		if data.shift.has("security"):
			if not unit.get("bonus_claimed") is bool or not unit.get("reinforcement") is bool: return false
			for field in ["repair_left","boot_left","retire_left"]:
				var time = unit.get(field)
				if not time is float or not is_finite(time) or time < 0.0: return false
			var kind = unit.get("kind")
			if not kind is int or kind < 0 or kind >= Security.REPAIR.size(): return false
			# The original shutdown tier can differ from the current alert.
			if unit.repair_left > Security.repair_seconds(kind,0,completed): return false
			if unit.boot_left > 3.0 or unit.retire_left > 120.0: return false
			if (unit.boot_left > 0.0 or unit.repair_left > 0.0) and unit.get("health",0) > 0: return false
		if unit.has("collecting"):
			var request = unit.collecting
			if not request is Dictionary or not request.get("item") is int or not request.get("elapsed") is float: return false
			if not (request.elapsed >= 0.0 and request.elapsed < Turret.PICKUP_SECONDS): return false
			if request.item < 1 or request.item > items.records.size() or collecting.has(request.item): return false
			if not items.ground is Array or not items.ground.any(func(drop): return drop is Array and drop.size() == 2 and drop[0] == request.item): return false
			collecting[request.item] = true
		var seen = unit.get("sensed_cargo",0)
		if not seen is int or seen < 0 or seen > unit.get("cargo",[]).size(): return false
		for id in unit.get("cargo",[]):
			if not id is int or id < 1 or id > items.records.size() or cargo.has(id): return false
			cargo[id] = true
	if not cargo.is_empty():
		for id in carried:
			if cargo.has(id): return false
		for drop in items.ground + items.sites:
			if cargo.has(drop[0]): return false
		for box in w.boxes:
			for id in box.loot:
				if cargo.has(id): return false
	if a.has("zipper"):
		var latch = a.zipper
		if not latch is Dictionary or not latch.get("index") is int or latch.index < 0 or latch.get("height") not in [1,2]:
			return false
		var slot = latch.get("slot", &"armbinder")
		if slot == Binding.BEADS:
			if not a.wear.has(slot) or not latch.get("bead_start") is float or not (a.wear[slot].durability <= latch.bead_start and latch.bead_start <= 100.0): return false
		if slot not in [Binding.BEADS, Binding.SUIT_FRONT, Binding.SUIT_BACK, &"armbinder"] or not _has_target(a.wear, slot): return false
		if slot == Binding.JACKET_WRIST and not Binding.ZIPPERS.has(a.wear[slot].kind): return false
		if slot in Binding.SUIT_ZIPS:
			var row: Dictionary = a.wear[Binding.SUIT_FRONT]
			if row.kind == Binding.Kind.LATEX_SUIT_II: return false
			var locks: int = row.get("suit_locks", 3 if row.has_lock else 0)
			if locks & (2 if slot == Binding.SUIT_BACK else 1): return false
		elif a.wear.has(Binding.SUIT_FRONT): return false
		if not latch.get("origin") is Vector2 or not latch.origin.is_finite():
			return false
	if data.has("crouch_pickup"):
		var request = data.crouch_pickup
		if not request is Dictionary or request.get("slot") not in [1,2] or a.posture != 0 or a.get("motion",{}).get("posture_target") != 3:
			return false
		if request.has("door"):
			if request.has("item") or not request.door is int or request.door < 0 or request.door >= w.doors.size() or not request.get("drag") is bool:
				return false
		elif not request.get("item") is int or request.item < 1 or request.item > items.records.size():
			return false
	if data.has("action"):
		var action = data.action
		if not action is Dictionary or not action.get("slot") is StringName or not _has_target(a.wear,action.slot):
			return false
		if action.has("bead_pull"):
			var pull = action.bead_pull
			if action.slot != Binding.BEADS or action.get("method") != Binding.Method.UNTIE or action.has("tool"): return false
			if not pull is Dictionary or not pull.has_all(BEAD_PULL): return false
			if not pull.bead_steps is int or pull.bead_steps < 1 or pull.bead_steps > 10: return false
			if not pull.bead_chain is int or pull.bead_chain < 0 or pull.bead_chain >= pull.bead_steps: return false
			if not pull.bead_effort is float or not (pull.bead_effort >= 0.0 and pull.bead_effort < 1.0): return false
			if not pull.bead_elapsed is float or not (pull.bead_elapsed >= 0.0 and pull.bead_elapsed < 0.15): return false
		if action.has("suit_hand_site"):
			if action.slot != Binding.SUIT_FRONT or a.wear[action.slot].kind != Binding.Kind.LATEX_SUIT_II or action.suit_hand_site not in Binding.SUIT_HANDS or not action.has("tool") or action.get("method") != Binding.Method.CUT: return false
		if Binding.covered_by_tape(a.wear,action.slot): return false
		if action.slot in Binding.TAPE_SLOTS:
			if a.wear.has(Binding.SUIT_FRONT) or action.get("method") not in Binding.TAPE_METHODS: return false
			if action.has("tool") != (action.method == Binding.Method.CUT): return false
			if action.method == Binding.Method.CUT and data.has("trial"): return false
		if revision >= CHEST_REVISION and action.slot in Binding.CHEST_SLOTS and action.slot == chest_rope_slot(a.wear):
			if action.get("method") not in Binding.CHEST_ROPE_METHODS or action.has("tool") != (action.method == Binding.Method.CUT):
				return false
		if action.has("tool") and (not action.tool is int or action.tool < 1 or action.tool > items.records.size()):
			return false
	if data.has("trial"):
		var trial = data.trial
		if data.has("pick") or not trial is Dictionary or not trial.has_all(["slot","sheet","slip","start","rng","state","sources","released"]):
			return false
		if trial.slot in Binding.TAPE_SLOTS and trial.slip: return false
		if not trial.state is Dictionary or not trial.state.has_all(SLIDE if trial.slip else PULL):
			return false
		for pair in [trial.state.held,trial.sources,trial.released]:
			if not pair is Array or pair.size() != 2:
				return false
		if not trial.sources[0] is Dictionary or not trial.sources[1] is Dictionary or not trial.rng is int:
			return false
		if data.has("action"):
			if data.action.slot != trial.slot or trial.has("removed"):
				return false
		elif trial.slip or not trial.slot is StringName:
			return false
		elif trial.has("removed"):
			if not trial.removed is Dictionary or not trial.removed.has_all(["kind","level","advanced"]):
				return false
			if not _valid_bindings(trial,{trial.slot:trial.removed},true):
				return false
		elif not _has_target(a.wear,trial.slot):
			return false
		if revision >= CHEST_REVISION and chest_rope_trial(trial,chest_rope_slot(a.wear)):
			return false
	if data.has("pick"):
		var pick = data.pick
		if not pick is Dictionary or not pick.has_all(PickTrial.FIELDS) or not pick.zones is Array or pick.zones.is_empty():
			return false
		if not pick.door_index is int or pick.door_index < -1 or pick.door_index >= w.doors.size():
			return false
		if pick.door_index >= 0:
			return pick.tool_slot is int and pick.tool_slot >= 0 and pick.tool_slot < items.held.size() and items.held[pick.tool_slot] > 0
		return data.has("action") and data.action.has("tool") and data.action.method == Binding.Method.PICK
	return true

# The old whitebox prototype used the inner wrap's two slots.
static func _upgrade_trial_belt(data: Dictionary) -> void:
	for section in ["actor","shift"]:
		if not data.get(section) is Dictionary: continue
		var rows = data[section].get("wear" if section == "actor" else "loadout")
		if not rows is Dictionary or rows.has(Binding.CHASTITY) or rows.has(&"anus"): continue
		var old = rows.get(&"vagina_outer")
		if not old is Dictionary or old.get("kind") != Binding.Kind.CHASTITY_BELT: continue
		rows.erase(&"vagina_outer")
		rows[Binding.CHASTITY] = old
		if section == "shift":
			if not data.shift.get("timers") is Dictionary: continue
			var locks = data.shift.timers.get("_last_locks")
			if locks is Dictionary and locks.has(&"vagina_outer"):
				locks[Binding.CHASTITY] = locks[&"vagina_outer"]
				locks.erase(&"vagina_outer")
		else:
			for key in ["action","trial","cast"]:
				var field := "_cast_slot" if key == "cast" else "slot"
				if data.get(key) is Dictionary and data[key].get(field) in Binding.CrotchGear.covered:
					data.erase(key)
					if key == "action": data.erase("pick")

const DEBUG_ERROR := "原版不能读取调试地图，请在普通对局中存档。"
const PATROL_ERROR := "原版要求前两台移动敌人依次为无人机、拘束盒，不能用铁男或临时增援代替。"
const MOUNT_ERROR := "炮台与原版地图不符，请恢复原炮位。新地图需保留 4～7 台。"
const TERMS_ERROR := "开局条例或条例进度与原版不兼容，无法保存此局。"

# 公开版会直接复用场景中的前两个节点，不会根据存档更换它们的脚本。
static func _roster_error(units: Array) -> String:
	if units.size() < 2: return PATROL_ERROR
	var reserve := 0
	for i in units.size():
		var row = units[i]
		if not row is Dictionary: return PATROL_ERROR
		if i < 2 and (row.get("kind") != Routes.BASE[i][0] or row.has("iron") or row.get("reinforcement", false) or row.get("reserve", false)):
			return PATROL_ERROR
		if row.get("reserve", false):
			if reserve >= Routes.EXTRA.size() or row.has("iron") or row.get("kind") != Routes.EXTRA[reserve][0]:
				return "后备巡卫顺序与原版不符，无法正常配发密码卡。"
			reserve += 1
	return ""

static func _mount_error(indices: Variant, turrets: Variant, deployed: Variant) -> String:
	if not indices is Array or not turrets is Array or not deployed is Array: return MOUNT_ERROR
	if deployed.size() > Turret.IRON_LIMIT or indices.size() + deployed.size() != turrets.size(): return MOUNT_ERROR
	if indices.size() < Turret.BASE_COUNT or indices.size() > Turret.BASE_COUNT + 3: return MOUNT_ERROR
	var seen := {}
	for index in indices:
		if not index is int or index < 0 or index >= Turret.SITE_COUNT or seen.has(index): return MOUNT_ERROR
		seen[index] = true
	return ""

static func stage_error(stage, snapshot: Dictionary = {}) -> String:
	if stage.debug_factory: return DEBUG_ERROR
	var e = stage.get_node("PatrolEncounter")
	var units := []
	for unit in e.saved_enemies():
		if unit.kind == Turret.Kind.TURRET: continue
		var row := {"kind":unit.kind,"reinforcement":unit.reinforcement,"reserve":unit in e._reserve}
		if unit.iron: row.iron = true
		units.append(row)
	var error := _roster_error(units)
	if not error.is_empty(): return error
	var indices: Array = e.mount_indices
	var turrets: Array = e.saved_turrets()
	var fixed: int = turrets.size() - e.iron_mounts.size()
	if fixed < 0 or e.iron_mounts.size() > Turret.IRON_LIMIT: return MOUNT_ERROR
	for i in e.iron_mounts.size():
		if turrets[fixed + i] != e.iron_mounts[i]: return MOUNT_ERROR
	if not snapshot.is_empty():
		if snapshot.get("mount_indices", []) != indices or not snapshot.get("turrets") is Array or snapshot.turrets.size() != turrets.size(): return MOUNT_ERROR
	var indexed: bool = not indices.is_empty()
	if indexed and not _mount_error(indices,turrets,e.iron_mounts).is_empty(): return MOUNT_ERROR
	# 按原版 start_shift 的分支验证实际位置，旧地图仍沿用原有固定炮位。
	var modern: bool = indexed and stage.get_node("Floor").active_plan.has("turret_candidates")
	var sites: PackedVector2Array = e._ambush_sites() if modern else e._legacy_sites()
	if not modern and sites.size() != fixed: return MOUNT_ERROR
	for i in fixed:
		var index: int = indices[i] if modern else i
		if index >= sites.size() or not sites[index].is_equal_approx(turrets[i].global_position): return MOUNT_ERROR
	return ""

static func compatibility_error(data: Dictionary) -> String:
	if data.is_empty(): return "本局没有可保存的数据。"
	if data.get("items") is Dictionary and data.items.get("pocket_error") is String: return data.items.pocket_error
	if data.get("debug") is bool and data.debug: return DEBUG_ERROR
	if not data.has_all(["id","debug","time","room","seed","prior"]) or not data.debug is bool or not data.seed is int:
		return "对局缺少原版所需的存档信息。"
	if not data.id is String or data.id.length() != 32 or not data.time is String or not data.room is String:
		return "对局的存档信息异常。"
	var shift = data.get("shift")
	if not shift is Dictionary or not shift.get("units") is Array: return "对局缺少巡卫数据。"
	if data.get("actor") is Dictionary:
		var wear = data.actor.get("wear", {})
		var held = data.items.get("held", []) if data.get("items") is Dictionary else []
		if wear is Dictionary and held is Array and held.size() == 4 and (Binding.has_separate_tape(wear) or wear.has(Binding.TAPE_OUTER)):
			if held[Inventory.Slot.RIGHT_HAND] or (Binding.hand_capacity(wear) == 0 and held[Inventory.Slot.LEFT_HAND]):
				return "手部胶带与手持物品不符合原版存档规则，请先把手中的物品移到背包等位置。"
		for rows in [data.actor.get("wear", {}), shift.get("loadout", {})]:
			if not rows is Dictionary or not rows.get(&"armbinder", {}) is Dictionary: continue
			var sleeve = rows.get(&"armbinder", {}).get("kind")
			if (sleeve == Binding.Kind.PRAYER_ARMBINDER and data.get("primary_family", Binding.Family.LEATHER) != Binding.Family.LEATHER) or (sleeve == Binding.Kind.PRAYER_BAG and data.get("primary_family", Binding.Family.LEATHER) != Binding.Family.ROPE):
				return "身上的祈祷款与收押记录材质冲突，请移除当前祈祷款或在再次收押后保存。"
	if shift.has("mod_roster"): return "独立版专用敌人配置不能写入原版。"
	var error := _roster_error(shift.units)
	if not error.is_empty(): return error
	if shift.has("mount_indices"):
		error = _mount_error(shift.mount_indices,shift.get("turrets"),shift.get("iron_sites",[]))
		if not error.is_empty(): return error
	var selection = data.get("terms", {})
	var progress = data.get("term_progress", {})
	if not Terms.valid(selection) or not progress is Dictionary: return TERMS_ERROR
	for key in progress:
		if not key is String or not progress[key] is int or progress[key] <= 0 or progress[key] > Terms.limit(key,selection): return TERMS_ERROR
	var opening := Alert.new()
	if not data.get("initial_alert",0) is int: return TERMS_ERROR
	opening.value = data.get("initial_alert",0)
	for key in selection:
		if opening.unavailable(key,selection[key],selection): return TERMS_ERROR
	if not K9Save.decode(data.duplicate(true)): return "当前穿戴与 K9 开局条例不一致，请检查装备后再保存。"
	if not _can_restore(data): return "本局未通过原版存档校验，请检查装备、物品或正在进行的动作。"
	return ""

static func _read(file: String) -> Dictionary:
	if not FileAccess.file_exists(file):
		return {}
	var f := FileAccess.open(file, FileAccess.READ)
	if not f or f.get_length() < 41 or f.get_length() > 16777216 or f.get_buffer(4).get_string_from_ascii() != MAGIC:
		return {"error":"存档损坏"}
	var version := f.get_32()
	if version != VERSION:
		return {"error":"存档版本不兼容","incompatible":true}
	var digest := f.get_buffer(32)
	var bytes := f.get_buffer(f.get_length() - f.get_position())
	if digest != _hash(bytes):
		return {"error":"存档损坏"}
	var data = bytes_to_var(bytes)
	if not data is Dictionary or not data.has_all(["id","debug","time","room","seed","prior"]):
		return {"error":"存档不完整"}
	# 布局路径和练习位移由本地配置提供，不接受存档指定的值。
	data.erase("_panel_scene")
	data.erase("_panel_chase")
	if not data.id is String or data.id.length() != 32 or not data.time is String or not data.room is String:
		return {"error":"存档信息异常"}
	if data.get("k9") is Dictionary and data.k9.get("version") is int and data.k9.version != K9Save.VERSION:
		return {"error":"K9 存档版本不兼容","incompatible":true}
	if not K9Save.decode(data): return {"error":"存档数据异常"}
	if data.debug is bool and data.debug: _upgrade_trial_belt(data)
	if not data.debug is bool or not data.seed is int or not _can_restore(data):
		return {"error":"存档数据异常"}
	if data.debug and not BuildMode.allows_tools():
		return {"error":"无法读取调试存档"}
	return {"data":data,"digest":digest}

static func read(slot: int) -> Dictionary:
	var main := _read(path(slot))
	if main.has("data") or main.get("incompatible",false):
		return _scene_record(slot, main)
	var previous := _read(path(slot) + ".bak")
	if previous.has("data"):
		previous.backup = true
		return _scene_record(slot, previous)
	return previous if main.is_empty() else main

static func _scene_record(slot: int, record: Dictionary) -> Dictionary:
	if record.has("digest") and BuildMode.allows_panel():
		var file := "user://mod_scene_layouts/%d-%s.bin" % [slot,record.digest.hex_encode()]
		if FileAccess.file_exists(file): record.data._panel_scene = file
	return record

static func same_revision(a: Dictionary, b: Dictionary) -> bool:
	# Two saves from the same run can share a timestamp.
	return a.get("digest") == b.get("digest") and a.get("backup") == b.get("backup") and a.get("error") == b.get("error")

static func deletion_revision(slot: int) -> Dictionary:
	var revision := {}
	for file in [path(slot),path(slot)+".bak"]:
		if FileAccess.file_exists(file):
			var hash := FileAccess.get_sha256(file)
			if hash.is_empty(): return {}
			revision[file] = hash
	return revision

static func erase(slot: int, expected: Dictionary, revision: Dictionary) -> String:
	if slot < 1 or slot > COUNT or expected.is_empty() or revision.is_empty():
		return "无法删除存档"
	if not same_revision(expected,read(slot)) or revision != deletion_revision(slot):
		return "存档已更新，请重新选择"
	# Remove the fallback first. If interrupted, keep the playable copy until last.
	var files := [path(slot),path(slot)+".bak"]
	if not expected.has("backup"): files.reverse()
	for file in files:
		if revision.has(file) and DirAccess.remove_absolute(file) != OK:
			return "删除失败，请检查存档目录权限"
	return ""

static func write(slot: int, data: Dictionary, expected = null) -> bool:
	last_error = ""
	if data.has("_panel_scene") or data.has("_panel_chase"):
		data = data.duplicate()
		data.erase("_panel_scene")
		data.erase("_panel_chase")
	if BuildMode.allows_panel() and not data.get("debug",false):
		# 对局仍用原版写入和备份流程。先验证，避免不兼容的数据改动原版存档。
		last_error = compatibility_error(data)
		if not last_error.is_empty(): return false
		var tree := Engine.get_main_loop() as SceneTree
		var stage := tree.current_scene if tree else null
		if stage and stage.has_node("PatrolEncounter") and stage.get("run_seed") == data.seed:
			last_error = stage_error(stage,data.shift)
			if not last_error.is_empty(): return false
	if data.is_empty(): return false
	var file := path(slot)
	var temp := file + ".%d.tmp" % OS.get_process_id()
	var ok := _write_temp(temp,data)
	if ok:
		var current := read(slot)
		ok = not current.get("incompatible",false) and (expected == null or same_revision(expected,current))
		if ok and BuildMode.allows_panel():
			var tree := Engine.get_main_loop() as SceneTree
			var stage := tree.current_scene if tree else null
			var layout_file := "user://mod_scene_layouts/%d-%s.bin" % [slot,_hash(var_to_bytes(data)).hex_encode()]
			if stage and stage.has_meta(&"mod_scene_layout"):
				ok = stage.get_meta(&"mod_scene_layout").commit_save(layout_file, data)
				if not ok: last_error = "无法保存场景布局，原存档已保留。"
		if ok: ok = _replace(file,temp,current)
	if not ok and FileAccess.file_exists(temp):
		DirAccess.remove_absolute(temp)
	return ok

static func _write_temp(temp: String, data: Dictionary) -> bool:
	var bytes := var_to_bytes(data)
	var f := FileAccess.open(temp, FileAccess.WRITE)
	if not f:
		return false
	f.store_buffer(MAGIC.to_ascii_buffer())
	f.store_32(VERSION)
	f.store_buffer(_hash(bytes))
	f.store_buffer(bytes)
	f.flush()
	f.close()
	return _read(temp).has("data")

static func _replace(file: String, temp: String, current: Dictionary) -> bool:
	# Only a verified primary may replace the previous backup.
	var primary := current.has("data") and not current.has("backup")
	var old := file + ".bak" if primary else file + ".bad.%d.%d" % [OS.get_process_id(),Time.get_ticks_usec()]
	if FileAccess.file_exists(file) and DirAccess.rename_absolute(file, old) != OK:
		return false
	if DirAccess.rename_absolute(temp, file) == OK:
		return true
	if primary and not FileAccess.file_exists(file):
		DirAccess.rename_absolute(old, file)
	return false

static func load_run(tree: SceneTree, data: Dictionary) -> bool:
	if data.debug and not BuildMode.allows_tools(): return false
	tree.set_meta(PENDING, data)
	var scene: String = DEBUG_MAP if data.debug else ProjectSettings.get_setting_with_override("application/run/play_scene")
	if tree.change_scene_to_file(scene) != OK:
		tree.remove_meta(PENDING)
		return false
	tree.paused = false
	return true
