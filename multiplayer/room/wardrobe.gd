extends RefCounted
const R = preload("res://player/restraint.gd")
const U = preload("res://player/upper_rope_set.gd")
const GROUPS = [
	[&"eyes", &"mouth", &"neck"],
	[
		&"upper_rope",
		&"armbinder",
		&"suit",
		&"mid_upper_arm",
		&"above_elbow",
		&"below_elbow",
		&"mid_forearm",
		&"wrist",
		&"palm",
		&"fingers",
		&"tape_left",
		&"tape_together",
		&"nipples_outer",
		&"tape_right",
		&"shoulder_left",
		&"shoulder_right",
		&"wrist_rope",
		&"rope_shoulder_left",
		&"rope_shoulder_right",
		&"armbinder_upper_band",
		&"armbinder_wrist_band"
	],
	[
		&"thigh_root",
		&"mid_thigh",
		&"above_knee",
		&"below_knee",
		&"mid_calf",
		&"ankle",
		&"sole",
		&"toes",
		&"footwear"
	],
	[&"nipples", &"vagina_outer", &"egg_1", &"egg_2", &"egg_3"]
]
const NAMES = {
	&"upper_rope": "上身绳缚 · 整套",
	&"suit": "全身拘束衣",
	&"nipples_outer": "胸部 · 胸带 / 胸绳",
	&"nipples": "胸部 · 环",
	&"vagina_outer": "股间 · 皮带 / 股绳",
	&"tape_left": "胶带 · 分别包裹（左）",
	&"tape_right": "胶带 · 分别包裹（右）",
	&"tape_together": "胶带 · 双手一起",
	&"rope_shoulder_left": "左肩绳",
	&"rope_shoulder_right": "右肩绳",
	&"wrist_rope": "腕绳",
	&"egg_1": "跳蛋 1",
	&"egg_2": "跳蛋 2",
	&"egg_3": "跳蛋 3"
}
const ROPE_PARTS = [
	&"rope_shoulder_left",
	&"rope_shoulder_right",
	&"mid_upper_arm",
	&"above_elbow",
	&"below_elbow",
	&"mid_forearm",
	&"wrist_rope"
]
# Keep the native bit item for wear, sounds, chat and release rules.
# Only the final variant field in the co-op snapshot distinguishes the portrait.
const CLOTH = [16, 0, 0, 2]
const CLOTH_NAME = "白布口塞"
const EXTRA = [&"shoulder_left", &"shoulder_right", &"armbinder_upper_band", &"armbinder_wrist_band"]
const EGG = [&"egg_1", &"egg_2", &"egg_3"]
const FLAGS = [[0, 0], [1, 0], [0, 1]]
const COLORS = ["浅棕", "红色", "蓝色"]
const SITES = [&"anus_inner", &"vagina_inner"]
var slots = []
var catalog = {}
var shown = {}
var regions = {}
var allowed = {}
var labels = {}
var last_error = ""


func setup(room):
	slots = room.slots
	catalog = room.catalog
	slots.clear()
	catalog.clear()
	shown.clear()
	allowed.clear()
	var b = room.body
	var prev = b.primary_family
	for cat in GROUPS.size():
		for slot in GROUPS[cat]:
			slots.append(slot)
			regions[slot] = cat
			labels[slot] = NAMES.get(slot, room.orig.full_names_by_point.get(slot, str(slot)))
			catalog[slot] = []
			shown[slot] = []
			if slot == &"upper_rope":
				for i in 3:
					for front in 2:
						for back in 3:
							add(
								slot,
								[24, front, back, i + 2],
								COLORS[i] + " · " + U.FRONT_LABELS[front] + "＋" + U.BACK_LABELS[back]
							)
			elif slot in EGG:
				for site in 2:
					add(slot, [20, site, 0, 0], "跳蛋 · " + ["后庭内", "小穴内"][site])
			elif slot in EXTRA:
				add(
					slot,
					[12 if slot in [&"shoulder_left", &"shoulder_right"] else 14, 0, 0, 0],
					labels[slot],
					false
				)
			elif slot not in [&"rope_shoulder_left", &"rope_shoulder_right", &"wrist_rope"]:
				b.primary_family = 1
				for opt in b.sample_options(&"nipples" if slot == &"nipples_outer" else slot, true):
					var k = opt.kind
					if slot == &"nipples" and k not in [17, 25]:
						continue
					if slot == &"nipples_outer" and k in [17, 25]:
						continue
					var tag = str(opt.name)
					if k in [0, 1]:
						tag += ("（黑色）" if opt.advanced else "（红色）")
					add(slot, [k, int(opt.advanced), 0, int(opt.dildo_gag)], tag, slot != &"tape_right")
					if opt.advanced and k in [0, 1, 8]:
						add(slot, [k, 0, 1, 0], "深蓝皮革踝铐" if k == 8 else "强化皮带（蓝色）")
				if slot == &"mouth" and (room.host or room.net.updated35.has(1)):
					add(slot, CLOTH, CLOTH_NAME)
				if slot == &"thigh_root":
					add(slot, [29, 0, 0, 0], "腿环 · 两格收纳")
				var k = -1
				if slot == &"vagina_outer":
					k = 28
				elif slot in [&"palm", &"fingers", &"sole", &"toes"]:
					k = 19
				elif slot == &"nipples_outer" or catalog[slot].any(func(p): return p[0][0] == 0):
					k = 18
				if k != -1:
					var title = (
						"股绳" if k == 28 else ("胸绳" if slot == &"nipples_outer" else ("细拘束绳" if k == 19 else "拘束绳"))
					)
					for i in 3:
						add(slot, [k, FLAGS[i][0], FLAGS[i][1], 0], title + "（" + COLORS[i] + "）")
			if slot in ROPE_PARTS:
				for pair in catalog[&"upper_rope"]:
					add(slot, pair[0], pair[1], false)
	b.primary_family = prev


func add(slot, row, title, selectable = true):
	var pair = [row, title]
	catalog[slot].append(pair)
	if selectable:
		shown[slot].append(pair)
	allowed[[slots.find(slot)] + row] = selectable


func options(slot):
	return shown.get(slot, [])


func valid(row, equip = false):
	if not row is Array or row.size() != 5:
		return false
	for v in row:
		if not v is int:
			return false
	return allowed.get(row, false) if equip else allowed.has(row)


func real(b, slot):
	if slot == &"nipples_outer":
		return b.chest_belt_slot()
	if slot in [&"rope_shoulder_left", &"rope_shoulder_right"] and not b._worn.has(slot):
		return &"shoulder_left" if slot == &"rope_shoulder_left" else &"shoulder_right"
	return slot


func canonical(b, slot):
	if slot == &"anus":
		return &"vagina_outer"
	if slot == &"suit_back":
		return &"suit"
	var it = b._worn.get(slot)
	if it:
		if slot == &"nipples" and it.kind not in [17, 25]:
			return &"nipples_outer"
		if it.kind == 24 and slot in [&"shoulder_left", &"shoulder_right"]:
			return U.INNER_SHOULDERS[slot]
	return slot


func item_at(b, slot):
	if slot == &"upper_rope":
		if not b.upper_rope:
			return null
		for k in b._worn:
			if b._worn[k].kind == 24:
				return b._worn[k]
		return null
	var key = real(b, slot)
	var item = b._worn.get(key)
	return item if item and canonical(b, key) == slot else null


static func cloth_row(row):
	return row is Array and row.size() == 5 and row[1] == 16 and row[4] == 2


static func cloth_item(it):
	return it != null and it.kind == 16 and it.has_meta(&"white_cloth35")


static func title(it):
	return CLOTH_NAME if cloth_item(it) else it.display_name


func encode(idx, it):
	if cloth_item(it):
		return [idx] + CLOTH
	if it.kind == 24:
		var set_ = it.upper_rope
		return [idx, 24, set_.front, set_.back, set_.grade]
	if it.kind == 20:
		return [idx, 20, int(it.egg_site == &"vagina_inner"), 0, 0]
	return [idx, it.kind, int(it.advanced and not it.navy), int(it.navy), int(it.dildo_gag)]


func snapshot(b, worn, wear):
	for key in b._worn:
		if key == &"anus":
			continue
		var it = b._worn[key]
		var slot = canonical(b, key)
		var idx = slots.find(slot)
		if idx < 0:
			continue
		var row = encode(idx, it)
		if it.kind == 24:
			var group = slots.find(&"upper_rope")
			if not wear.has(group):
				worn.append(encode(group, it))
				wear[group] = [0., 0.]
			wear[group][0] += it.durability
			wear[group][1] += it.max_durability
		worn.append(row)
		wear[idx] = [float(it.durability), float(it.max_durability)]


func fits(b, row):
	var slot = slots[row[0]]
	var kind = row[1]
	if item_at(b, slot):
		return false
	if slot == &"upper_rope":
		if b.is_worn(&"armbinder") or b.is_worn(&"suit"):
			return false
		for key in ROPE_PARTS:
			if item_at(b, key):
				return false
		var wrist = b._worn.get(&"wrist")
		return not wrist or wrist.kind == 5
	if slot == &"wrist" and b._worn.has(&"wrist_rope") and kind != 5:
		return false
	if slot == &"nipples_outer" and kind == 18 and not b.can_equip_chest_rope():
		return false
	if slot == &"footwear" and (b._worn.has(&"sole") or b._worn.has(&"toes")):
		return false
	if slot == &"toes" and b._worn.has(&"footwear"):
		return false
	if slot in [&"tape_left", &"tape_right"] and (b._worn.has(&"tape_left") or b._worn.has(&"tape_right")):
		return false
	if b.covered_by_suit(real(b, slot)) or b.covered_by_armbinder(real(b, slot)):
		return false
	return true


func install(b, row, restoring = false):
	var slot = slots[row[0]]
	var k = row[1]
	last_error = ""
	if not restoring and not fits(b, row):
		last_error = (
			"胸绳需先穿好上身绳缚"
			if k == 18 and slot == &"nipples_outer" and not b.can_equip_chest_rope()
			else "该位置已占用或被外层装备覆盖"
		)
		return false
	b.primary_family = 4 if k in [18, 19, 24, 28] else 1
	if k == 24:
		if slot == &"upper_rope":
			b.equip_upper_rope(row[2], row[3], row[4], .8, false)
	elif k == 29:
		b.wear_garter()
	elif k == 20:
		var key = b.equip_egg(SITES[row[2]])
		if key != &"" and key != slot:
			b._worn[slot] = b._worn[key]
			b._worn.erase(key)
			b._refresh_equipment()
	else:
		b.equip_binding(real(b, slot), k, row[4] == 1, false, bool(row[2]), bool(row[3]), .8)
	update_material(b)
	for it in b._worn.values():
		it.has_lock = false
	var it = item_at(b, slot)
	if not it or it.kind != k:
		last_error = "未能穿戴，当前组合不兼容"
		return false
	if cloth_row(row):
		it.set_meta(&"white_cloth35", true)
	return true


func update_material(b):
	b.primary_family = 4 if b._worn.values().any(func(piece): return piece.kind in [18, 19, 24, 28]) else 1


func restore(b, rows):
	b._worn.clear()
	b._refresh_equipment()
	var want = {}
	for row in rows:
		want[slots[row[0]]] = row
	# Build the set first and remove only the missing pieces. This preserves
	# independent wear, including the hidden shoulders under a sleeve.
	if want.has(&"upper_rope"):
		install(b, want[&"upper_rope"], true)
		for point in ROPE_PARTS:
			if not want.has(point) or want[point][1] != 24:
				b._worn.erase(real(b, point))
		b._refresh_equipment()
	for slot in [&"nipples", &"egg_1", &"egg_2", &"egg_3", &"footwear"]:
		if want.has(slot):
			install(b, want[slot], true)
	for row in rows:
		var slot = slots[row[0]]
		if row[1] in [11, 12, 13, 14, 15, 17, 20, 24, 25, 26, 27] or slot == &"footwear":
			continue
		install(b, row, true)
	for slot in [&"tape_left", &"tape_right", &"tape_together", &"armbinder", &"suit"]:
		if want.has(slot) and not b._worn.has(slot):
			install(b, want[slot], true)
	for slot in EXTRA + [&"tape_left", &"tape_right"]:
		if not want.has(slot) and item_at(b, slot):
			b._worn.erase(slot)
	b._refresh_equipment()
	update_material(b)


func apply_wear(b, wear):
	for idx in wear:
		if slots[idx] == &"upper_rope":
			continue
		var it = item_at(b, slots[idx])
		if not it:
			continue
		var pair = wear[idx]
		it.max_durability = maxf(1., pair[1])
		it.durability = clampf(pair[0], 0., it.max_durability)
	b.durability_changed.emit()
