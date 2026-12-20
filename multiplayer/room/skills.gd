extends Node

# Only the local player's progress is stored. No per-frame skill packets.
const PROFILE = "user://house_coop_practice_v1.cfg"
const CAP = 8
const LEVEL_WEAR = .4
const LEG = [&"thigh_root", &"mid_thigh", &"above_knee", &"below_knee", &"mid_calf", &"ankle"]
const FOOT = [&"sole", &"toes", &"footwear"]
const ARM = [&"upper_arm_top", &"mid_upper_arm", &"above_elbow", &"below_elbow", &"mid_forearm"]
const HAND = [&"palm", &"fingers", &"wrist", &"armbinder"]
var room
var actor
var parts
var practice = {}
var dirty = false
var save_after = 0
var details
var next_text = 0


func setup(owner_room):
	room = owner_room
	actor = room.stage.player
	parts = room.body
	parts.net_skills = self
	var cfg = ConfigFile.new()
	if FileAccess.file_exists(PROFILE) and cfg.load(PROFILE) == OK and cfg.has_section("wear"):
		for key in cfg.get_section_keys("wear"):
			var value = cfg.get_value("wear", key, 0.0)
			if (value is float or value is int) and is_finite(value):
				practice[key] = clampf(float(value), 0., CAP * LEVEL_WEAR)
	parts.equipment_changed.connect(recalculate)
	parts.durability_changed.connect(recalculate)
	recalculate()
	details = room.widget(room.panel, Label.new(), 20, 396, 406, 36, "", 16, "95d7d2")
	details.clip_text = true
	room.panel.visibility_changed.connect(refresh_label)


func _exit_tree():
	if is_instance_valid(parts) and parts.net_skills == self:
		parts.net_skills = null
	if dirty:
		save_progress()


func save_progress():
	save_after = Time.get_ticks_msec() + 6000
	var cfg = ConfigFile.new()
	if FileAccess.file_exists(PROFILE):
		cfg.load(PROFILE)
	for key in practice:
		var old = cfg.get_value("wear", key, 0.0)
		if (old is float or old is int) and is_finite(old):
			practice[key] = minf(CAP * LEVEL_WEAR, maxf(practice[key], old))
		cfg.set_value("wear", key, practice[key])
	if cfg.save(PROFILE) == OK:
		dirty = false


func _process(_dt):
	var now = Time.get_ticks_msec()
	if dirty and now >= save_after:
		save_progress()
	if now >= next_text and is_instance_valid(details) and details.is_visible_in_tree():
		next_text = now + 125
		refresh_label()


func item_key(it):
	if it.kind == 24 and it.upper_rope:
		return "24_%d_%d_%d" % [it.upper_rope.front, it.upper_rope.back, it.upper_rope.grade]
	return "%d_%d_%d_%d" % [it.kind, int(it.advanced and not it.navy), int(it.navy), int(it.dildo_gag)]


func rank_for(key):
	return mini(CAP, floori((practice.get(key, 0.) + .000001) / LEVEL_WEAR))


func struggle_factor(item):
	return 1.0 + rank_for(item_key(item)) * .01


func credit(item, loss):
	if loss <= .000001 or item.initial_for(0) <= 0:
		return
	var key = item_key(item)
	var old = practice.get(key, 0.)
	if old >= CAP * LEVEL_WEAR:
		return
	var prior_rank = rank_for(key)
	practice[key] = minf(CAP * LEVEL_WEAR, old + loss / item.initial_for(0))
	if not dirty:
		save_after = Time.get_ticks_msec() + 5000
	dirty = true
	if prior_rank != rank_for(key) and is_instance_valid(room) and room.me:
		room.message("挣扎熟练度提升  ·  %s  +%d%%" % [item.display_name, rank_for(key)])


# Effects are deliberately small. Only durability below 50% restores
# any mobility. If several pieces affect one motion, the tightest wins.
func relief(ratio: float) -> float:
	return .02 * clampf(1. - 2. * ratio, 0., 1.)


func local_relief(group):
	var worst = -1.
	for slot in group:
		var it = parts._worn.get(slot)
		if it:
			worst = maxf(worst, it.durability / maxf(1., it.initial_for(0)))
	return relief(worst) if worst >= 0. else 0.


func recalculate():
	if not is_instance_valid(actor) or not is_instance_valid(parts):
		return
	actor.net_stride_relief = local_relief(LEG)
	actor.net_balance_relief = local_relief(FOOT)


# The host computes these at the start of an action using already
# replicated equipment data. Multiple restrictions don't compound.
func delay_factor(id, kind):
	if not is_instance_valid(room) or not room.states.has(id):
		return 1.
	var state = room.states[id]
	var peak = 0.
	for row in state[4]:
		var slot = room.slots[row[0]]
		var cost = 0.
		if kind == -1:
			if slot == &"eyes":
				cost = .12
			elif slot in HAND:
				cost = .10
			elif slot in ARM:
				cost = .08
		elif kind == 0 and slot in ARM:
			cost = .08
		elif kind == 1 and slot in LEG:
			cost = .08
		elif kind == 1 and slot in FOOT:
			cost = .05
		if cost > 0.:
			var pair = state[10].get(row[0], [])
			var initial = pair[1] if pair.size() >= 2 else 1.
			var replica = actor if room.me == id else room.actors.get(id)
			if is_instance_valid(replica) and replica.body._worn.has(slot):
				initial = maxf(initial, replica.body._worn[slot].initial_for(0))
			var rebate = relief(float(pair[0]) / maxf(1., initial)) if pair.size() >= 2 else 0.
			peak = maxf(peak, cost - rebate)
	return 1. + peak


func interaction_factor(id):
	return delay_factor(id, -1)


func attack_factor(id, kind):
	if kind != 0 and kind != 1:
		return 1.
	return delay_factor(id, kind)


func region_hint(slot):
	if slot in HAND:
		return "手部受限时禁止互动"
	if slot in ARM:
		return "影响互动和出拳间隔"
	if slot in LEG:
		if room.own_mode and actor.net_stride_relief > 0.0:
			return "步速恢复 %.1f%%" % (actor.net_stride_relief * 100.)
		return "影响步速和飞踢间隔"
	if slot in FOOT:
		if room.own_mode and actor.net_balance_relief > 0.0:
			return "平衡恢复 %.1f%%" % (actor.net_balance_relief * 100.)
		return "影响平衡和飞踢间隔"
	if slot == &"eyes":
		return "影响视野和互动速度"
	if slot == &"mouth":
		return "发言受限"
	if slot == &"neck":
		return "影响体力消耗"
	return "有效挣扎积累熟练度"


func refresh_label():
	if not is_instance_valid(room) or not is_instance_valid(details) or not details.is_visible_in_tree():
		return
	if (
		room.items.is_empty()
		or room.choices.is_empty()
		or room.itempick.selected < 0
		or room.itempick.selected >= room.items.size()
	):
		return
	var row = room.items[room.itempick.selected]
	var key = "%d_%d_%d_%d" % [row[0], int(row[1] and not row[2]), row[2], row[3]]
	if row[0] == 24:
		key = "24_%d_%d_%d" % [row[1], row[2], row[3]]
	var rank = rank_for(key)
	var pct = 100 if rank == CAP else clampi(int(100. * (practice.get(key, 0.) / LEVEL_WEAR - rank) + .0001), 0, 99)
	var progress = "已满" if rank == CAP else "下一级 %d%%" % pct
	details.text = "熟练度 +%d%%  ·  %s  ·  %s" % [rank, progress, region_hint(room.current_slot())]
