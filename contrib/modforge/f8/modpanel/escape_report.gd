extends RefCounted

const Round := preload("res://player/balance_struggle.gd")
const Binding := Round.Binding
const Slip := preload("res://player/slip_practice.gd")
const Assist := Round.Assist

var last := {}
var recent := PackedStringArray()

func clear() -> void:
	last = {}
	recent.clear()

func _number(value: float) -> String:
	return Assist.amount_text(value)

func _track(cap: bool) -> String:
	return "耐久上限" if cap else "剩余耐久"

func _actual(info: Dictionary) -> String:
	var grade: int = info.get("grade", -1)
	if grade == Slip.Grade.TIGHTEN:
		return "回紧后剩余耐久 +%s" % _number(absf(info.dealt))
	if grade == Slip.Grade.GRAZE:
		return "擦边，剩余耐久不变"
	return "实扣%s %s" % [_track(info.cap), _number(info.dealt)]

func record(info: Dictionary) -> void:
	if not Assist.display_enabled(): return
	last = info
	var row := _actual(last)
	if last.get("reason", "") != "": row += " · " + last.reason
	recent.insert(0, row)
	if recent.size() > 6: recent.resize(6)

# 练习只使用练习用的皮带，不读取实战角色的装备或条例。
func practice(item: Binding, game: Round, slip: Slip, grade := Slip.Grade.CLEAN, preview := true) -> Dictionary:
	var steps := Slip.damage_steps(grade, item, slip.dexterity) if slip else game.damage_steps(1, preview)
	var raw: float = steps.amount
	var amount := minf(raw, item.max_durability)
	var reason := ""
	if slip:
		amount = clampf(raw, item.slip_durability - item.slip_max_durability, item.slip_room())
	if grade == Slip.Grade.GRAZE:
		reason = "只碰到安全区，进入成功区并保持到判定结束才能扣耐久"
	elif not is_equal_approx(raw, amount):
		reason = "回紧最多恢复至当前上限" if raw < 0 else "已达到可扣耐久的上限"
	elif raw == 0.0 and grade == Slip.Grade.CLEAN and Assist.damage(slip != null) == 0:
		reason = "MOD 伤害倍率为 0，请调高%s伤害倍率" % ("滑脱" if slip else "挣扎")
	elif game and game.full_round_only and raw == 0.0:
		reason = "绳索需完成整轮，最后一组同时命中才扣耐久"
	return {"lines":steps.lines, "factors":steps.factors, "predicted":amount, "reason":reason, "cap":slip == null, "grade":grade if slip else -1}

func _width(lines: PackedStringArray, raw: Vector2, actual: Vector2, label: String) -> float:
	var width := raw.y - raw.x
	var shown := actual.y - actual.x
	var percent := 100.0 * shown / width if width > 0 else 0.0
	lines.append("%s宽度 %s → %s（%s%%）" % [label, _number(width), _number(shown), String.num(percent, 1)])
	return percent

func _window(game: Round, slip: Slip, lines: PackedStringArray) -> String:
	var ratio := 1.0 + Assist.extra_width(slip != null)
	lines.append("判定区设置 %s%%" % String.num(ratio * 100, 1))
	var widths := PackedStringArray()
	if slip:
		widths.append(String.num(_width(lines, slip.green, slip.green_zone(), "成功区"), 1))
	else:
		for side in 2:
			if game.zones[side].y > 0:
				var actual := _width(lines, game.zones[side], game.target_zone(side), "左侧" if side == 0 else "右侧")
				var percent := String.num(actual, 1)
				if not widths.has(percent): widths.append(percent)
	for width in widths:
		if float(width) < ratio * 100.0 - 0.05:
			lines.append("判定区扩展受轨道边缘限制")
			break
	return "/".join(widths) + "%" if not widths.is_empty() else "—"

func _timing(game: Round, slip: Slip, lines: PackedStringArray) -> String:
	var base := slip._base_hold if slip else game._base_hold
	var factor := slip.hold_factor if slip else game.hold_factor
	var seconds := slip.hold_seconds if slip else game.hold_seconds
	lines.append("基础保持 %s 秒 × 属性 %s" % [_number(base), _number(factor)])
	lines.append("× MOD %s%% = %s 秒" % [_number(Assist.hold_scale(slip != null) * 100.0), _number(seconds)])
	if slip and slip.binding.hook_assisted: lines.append("基础时间已计入挂钩减半效果")
	if seconds <= 0: lines.append("仍须命中判定区")
	return _number(seconds) + " 秒" if seconds > 0 else "命中即成"

func render(trial) -> Dictionary:
	var slip: Slip = trial.slip_board.trial
	var game: Round = trial.round_state
	var item: Binding = trial.binding
	var lines := PackedStringArray()
	var detail := PackedStringArray()
	var width := _window(game, slip, detail)
	var hold := _timing(game, slip, detail)
	var method := Binding.Method.SLIP if slip else Binding.Method.STRUGGLE
	var finished := slip.finished() if slip else game.phase == Round.Phase.FINISHED
	var prediction := "本轮已结束"
	var next := {}
	if not finished:
		if not trial.live:
			next = practice(item, game, slip)
		elif trial.inspector.body.binding_at(trial.target_slot) == item and trial.inspector.body.has_method("preview_escape"):
			next = trial.inspector.body.preview_escape(trial.target_slot, method, game)
	if not next.is_empty():
		prediction = "预计扣%s %s" % [_track(next.cap), _number(next.predicted)]
		lines.append("下次命中 · 主目标" if trial.live else "下次命中 · 练习皮带")
		lines.append_array(next.lines)
		if next.get("reason", "") != "": lines.append(next.reason)
		lines.append(prediction)
		if not trial.live: lines.append("练习不计天赋倍率、相邻拘束和条例")
	if not last.is_empty():
		lines.append("\n上次判定")
		lines.append_array(last.lines)
		if last.get("grade", -1) == Slip.Grade.TIGHTEN:
			lines.append("预计回紧 %s" % _number(absf(last.predicted)))
		else:
			lines.append("预计扣%s %s" % [_track(last.cap), _number(last.predicted)])
		lines.append(_actual(last))
		if last.get("reason", "") != "": lines.append(last.reason)
		if absf(last.predicted - last.dealt) >= 0.000001:
			lines.append("与预计相差 %s" % _number(absf(last.predicted - last.dealt)))
	lines.append("\n判定区与计时")
	lines.append_array(detail)
	if recent.size() > 1:
		lines.append("\n此前判定 · 从近到远")
		for i in range(1, recent.size()): lines.append(recent[i])
	# 本轮结束后保留最后一次判定的明细。上下两次受限原因相同时只显示一次。
	var current := next if not next.is_empty() else last
	var reason: String = current.get("reason", "")
	var actual := recent[0] if not recent.is_empty() else ""
	if not reason.is_empty() and last.get("reason", "") == reason: actual = _actual(last)
	return {"damage":"×" + _number(Assist.damage(slip != null)), "width":width, "hold":hold,
		"prediction":prediction, "actual":actual, "lines":lines, "factors":current.get("factors", {}), "reason":reason}
