extends RefCounted

const Binding := preload("res://player/restraint.gd")
const Balance := preload("res://player/balance_struggle.gd")
const Slip := preload("res://player/slip_practice.gd")
const Assist := Balance.Assist
const Terms := preload("res://factory/terms.gd")

static func _n(value: float) -> String:
	return Assist.amount_text(value).trim_suffix(".0")

static func _rule(key: String) -> String:
	return "%s %d级 ×%s" % [Terms.RULES[key][1], Terms.rank(key), _n(1.0 - Terms.factor(key))]

static func _talent(body) -> String:
	return "力量满级 ×1.5" if body.struggle_power() > 1.0 else "力量未满 ×1"

static func _factor(lines: PackedStringArray, label: String, amount: float, factor: float, summary := PackedStringArray()) -> float:
	var result := amount * factor
	lines.append("%s ×%s → %s" % [label, _n(factor), _n(result)])
	summary.append(label + "×" + _n(factor))
	return result

static func _record(lines: PackedStringArray, predicted: float, cap: bool, reason: String, factors: Dictionary, grade := -1) -> Dictionary:
	return {"lines":lines, "predicted":predicted, "cap":cap, "reason":reason, "grade":grade, "factors":factors}

static func blocked(body, slot: StringName, item: Binding, method: Binding.Method, grade: int, game: Balance, dex: int, preview: bool) -> Dictionary:
	var sliding := method == Binding.Method.SLIP
	var why := "此装备无法使用该方式，请换一种方式"
	var factors := {"base":"—", "attribute":"—", "talent":"不适用", "rule":"不适用", "restraint":"不适用"}
	if item:
		var divisor: int = body._escape_divisor(body.occupied_neighbors(slot, method))
		if sliding and item.has_slip_track:
			factors = Slip.damage_steps(grade, item, dex, divisor).factors
			if grade == Slip.Grade.CLEAN: factors.rule = _rule("grip")
		elif game:
			factors = game.damage_steps(divisor, preview).factors
			if body.get_parent() and body.get_parent().get("build"): factors.talent = _talent(body)
			factors.rule = _rule("tight")
	if not item: why = "目标已移除，请重新选择"
	elif body.covered_by_suit(slot): why = "全身衣遮挡，请先脱下全身衣"
	elif body.covered_by_tape(slot): why = "胶带遮挡，请先移除外层胶带"
	elif sliding:
		if not item.has_slip_track: why = "没有滑脱耐久，请换一种方式"
		elif item.slip_floor_ratio() > 0.0 and item.slip_room() <= 0.000001:
			why = "达到加固带下限，请先降低加固带耐久"
			factors.restraint = "加固下限 " + _n(item.slip_floor_ratio() * item.initial_for(method))
		elif body.upper_slip_factor(item) == 0.0:
			why = "两肩固定，请先解开一侧肩绳"
			factors.restraint = "肩绳×0"
		elif item.state(method) >= Binding.State.LOOSE: why = "已松动，改为持续滑脱"
		elif item.is_sleeve and not body.sleeve_allows_slip_attempt(item): why = "肩带仍在固定，请先松开肩带"
		elif item.has_lock and item.kind == Binding.Kind.HIGH_HEELS: why = "高跟鞋已锁定，请先开锁"
		else: why = "当前不满足滑脱条件，请先降低耐久"
	elif item.kind in [Binding.Kind.HARNESS_GAG, Binding.Kind.MUZZLE] and body.muzzle_factor() == 0.0:
		why = "口套紧勒，请先松开口套"
		factors.restraint = "口套×0"
	elif body.cuffed_wrist(item): why = "手铐限制腕绳，请先解开手铐"
	elif item.kind == Binding.Kind.PLUG_CORE: why = "口栓锁定或已移除，请检查口栓"
	elif item.gear and item.gear.struggle_requires_palm_and_fingers and body.palm_finger_count > 0:
		why = "手掌或手指受限，请先解除手部拘束"
	return _record(PackedStringArray([why]), 0.0, not sliding and item != null and not item.leaking, why, factors, grade if sliding else -1)

static func _site(body, slot: StringName) -> String:
	if slot == &"armbinder": return "双臂"
	for group in body.REGIONS[1].groups:
		for part in group.parts:
			for leaf in (part[2] if part.size() > 2 else [part]):
				if leaf[0] == slot: return leaf[1]
	return "部位"

static func _percent(ratio: float) -> String:
	return String.num(ratio * 100.0, 1).trim_suffix(".0") + "%"

static func _lock_text(item: Binding, force: int, limit: float, lines: PackedStringArray) -> String:
	var initial := item.initial_for(Binding.Method.STRUGGLE)
	var floor_amount := initial * (Binding.LOCK_BREAK_STRENGTH - maxi(0, force)) / Binding.LOCK_BREAK_STRENGTH
	lines.append("破锁需力量 %d，当前 %d" % [Binding.LOCK_BREAK_STRENGTH, force])
	lines.append("下限 %s × (%d − %d) ÷ %d" % [_n(initial), Binding.LOCK_BREAK_STRENGTH, maxi(0, force), Binding.LOCK_BREAK_STRENGTH])
	var text := "锁定下限%s，当前%s，可扣%s" % [_n(floor_amount), _n(item.durability), _n(limit)]
	lines.append(text)
	return text

static func pull(body, slot: StringName, item: Binding, game: Balance, divisor: int, limit: float, arm: float, preview: bool, force: int, details: Dictionary) -> Dictionary:
	var steps: Dictionary = game.damage_steps(divisor, preview)
	var lines: PackedStringArray = steps.lines
	var factors: Dictionary = steps.factors
	factors.talent = _talent(body)
	factors.rule = _rule("tight")
	var restrictions := PackedStringArray()
	var loss := _factor(lines, "条例·紧密缝制", steps.amount, 1.0 - Terms.factor("tight"))
	var why := ""
	if Assist.damage(false) == 0.0: why = "挣扎倍率为 0，请调高 MOD 伤害倍率"
	elif game.full_round_only and steps.amount == 0.0: why = "紧绷绳索需完成整轮，最后一组才扣耐久"
	var power: float = body.struggle_power()
	if power != 1.0: loss = _factor(lines, "力量满级", loss, power)
	if item.hook_assisted: loss = _factor(lines, "挂钩", loss, 2.0, restrictions)
	if (item.kind == Binding.Kind.JACKET and body.jacket_upper()) or (item.kind == Binding.Kind.JACKET_BAND and body.jacket_wrist()):
		loss = _factor(lines, "拘束衣双带", loss, 0.5, restrictions)
	if item.kind in [Binding.Kind.HARNESS_GAG, Binding.Kind.MUZZLE]:
		loss = _factor(lines, "口套", loss, body.muzzle_factor(), restrictions)
	if item.has_lock and item.family == Binding.Family.LEATHER:
		loss = _factor(lines, "皮革锁", loss, 0.5, restrictions)
	if details.has("choices"):
		var choices: Dictionary = details.choices
		if not details.has("blocked"):
			loss = _factor(lines, "选位", loss, 0.0, restrictions)
			var hint := "当前部位不能挣扎，请先解除限制"
			if not choices.is_empty():
				var highest: float = choices.values().max()
				var current := item.remaining_ratio(Binding.Method.STRUGGLE)
				hint = "单手套当前%s，请选★%s（最高%s）" % [_percent(current), _site(body, choices.find_key(highest)), _percent(highest)]
			lines.append(hint)
			if why.is_empty(): why = hint
		else:
			var band: float = body.reinforcement_damage_factor(slot)
			var count: int = details.blocked
			if count > 0:
				lines.append("每处阻挡减20%，最低为 0")
				loss = _factor(lines, "阻挡%d处" % count, loss, arm / band, restrictions)
				if arm == 0.0 and why.is_empty(): why = "%d处阻挡已抵消伤害，请先解开受限部位" % count
			if band != 1.0: loss = _factor(lines, "加固带", loss, band, restrictions)
	factors.restraint = " ".join(restrictions) if not restrictions.is_empty() else "无限制 ×1"
	# 与游戏保持相同的乘法分组，避免浮点误差影响边界值。
	loss = (1.0 - Terms.factor("tight")) * steps.amount * body._struggle_factor(item) * arm
	var before := item.durability if item.leaking else item.max_durability
	if not is_inf(limit):
		var text := _lock_text(item, force, limit, lines)
		if limit <= 0.0: why = text + "，请提高力量"
		elif why.is_empty(): why = text
		loss = minf(loss, limit)
	if loss > before: why = "剩余耐久不足" if item.leaking else "耐久上限不足"
	loss = minf(loss, item.max_durability)
	var predicted := before - maxf(0.0, snappedf(before - loss, 0.000001)) if loss > 0.0 else 0.0
	if loss > 0.0 and predicted == 0.0: why = "小于耐久计量精度，请调高伤害倍率"
	lines.append(("当前耐久 " if item.leaking else "耐久上限 ") + _n(before) + " → " + _n(before - predicted))
	return _record(lines, predicted, not item.leaking, why, factors)

static func slip(body, item: Binding, dexterity: int, divisor: int, grade: Slip.Grade) -> Dictionary:
	var steps: Dictionary = Slip.damage_steps(grade, item, dexterity, divisor)
	var lines: PackedStringArray = steps.lines
	var factors: Dictionary = steps.factors
	var before := item.slip_durability
	var loss: float = steps.amount
	var why := ""
	if grade == Slip.Grade.GRAZE:
		return _record(lines, 0.0, false, "擦边不扣耐久，请在成功区内保持", factors, grade)
	if grade == Slip.Grade.TIGHTEN:
		var after := minf(item.slip_max_durability, before - loss)
		why = "滑脱失败，改为回紧"
		if after < before - loss: why = "滑脱失败，回紧受耐久上限限制"
		lines.append("回紧 " + _n(before) + " → " + _n(after))
		return _record(lines, before - after, false, why, factors, grade)
	if Assist.damage(true) == 0.0: why = "滑脱倍率为 0，请调高 MOD 伤害倍率"
	factors.rule = _rule("grip")
	var restrictions := PackedStringArray()
	loss = _factor(lines, "条例·防滑内衬", loss, 1.0 - Terms.factor("grip"))
	if body.harness_secures_blindfold(item): loss = _factor(lines, "马具口球", loss, 0.5, restrictions)
	elif item.upper_rope: loss = _factor(lines, "肩绳", loss, body.upper_slip_factor(item), restrictions)
	if item.hook_assisted: loss = _factor(lines, "挂钩", loss, 2.0, restrictions)
	if item.oiled_slips > 0 and loss > 0.0 and before > 0.0:
		loss = _factor(lines, "润滑", loss, 2.0, restrictions)
	var room := item.slip_room()
	if item.slip_floor_ratio() > 0.0:
		var floor_text := "加固带下限 " + _n(before - room)
		lines.append(floor_text)
		restrictions.append(floor_text)
	factors.restraint = " ".join(restrictions) if not restrictions.is_empty() else "无限制 ×1"
	if room < loss: why = "达到加固带下限，请先降低加固带耐久" if item.slip_floor_ratio() > 0.0 else "剩余耐久不足"
	var predicted := minf(room, loss)
	lines.append("滑脱耐久 " + _n(before) + " → " + _n(before - predicted))
	return _record(lines, predicted, false, why, factors, grade)
