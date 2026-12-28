extends SceneTree

# Checks that each spell's own .tres is the only source of its data, text and saved id.
const FOLDER := "res://player/"
const Talents := preload("res://player/talent_build.gd")
# Saved runs and presets store these ids, so neither a name nor its order may change.
const IDS := ["perception_spell", "unlock_spell", "magic_bolt_spell", "muscle_spell", "decoy_spell", "invisible_spell", "calm_spell",
	"remote_spell", "burst_spell", "blade_spell", "teleport_spell", "dazzle_spell", "blink_spell"]
# Every spell must set the first list, and its own row below. A field left out or misspelled in the .tres
# raises no error: it silently keeps the default.
const COMMON := ["resource_name", "hint", "mana_cost", "cooldown", "sound", "tint"]
const NEEDS := {
	"perception_spell": ["conditions", "brief", "voice"],
	"unlock_spell": ["conditions", "effect", "brief", "voice"],
	"magic_bolt_spell": ["conditions", "effect", "brief", "voice", "damage", "charge_casts", "charge_multiplier", "blind_deviation"],
	"muscle_spell": ["conditions", "effect", "slot_cost", "instant", "status_text", "voice", "uses", "bonus"],
	"decoy_spell": ["conditions", "effect", "slot_cost", "aim_prompt", "voice", "duration"],
	"invisible_spell": ["conditions", "effect", "slot_cost", "require_both", "cooldown_after", "status_text", "voice", "duration"],
	"calm_spell": ["conditions", "effect", "slot_cost", "cooldown_after", "brief", "status_text", "voice", "duration", "retain"],
	"remote_spell": ["conditions", "effect", "slot_cost", "brief", "aim_prompt", "voice"],
	"burst_spell": ["conditions", "effect", "slot_cost", "aim_prompt", "voice", "reach", "damage"],
	"blade_spell": ["conditions", "effect", "slot_cost", "brief", "voice", "uses"],
	"teleport_spell": ["effect", "slot_cost"],
	"dazzle_spell": ["conditions", "effect", "slot_cost", "instant", "brief", "voice", "reach", "stun_seconds", "resist_seconds"],
	"blink_spell": ["conditions", "effect", "slot_cost", "instant", "aim_prompt", "voice", "reach"],
}
const Face := preload("res://factory/command_face.gd")
const Card := preload("res://factory/speech_card.gd")
const Barks := preload("res://factory/action_barks.gd")
const Guide := preload("res://factory/guide_catalog.gd")
const Strip := preload("res://factory/status_strip.gd")
const Fx := preload("res://factory/spell_fx.gd")
var checks := 0
var failures := 0
var stage
var p

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if ok: return
	failures += 1
	push_error("Spells: " + message)

func names(spells: Array) -> Array:
	return spells.map(func(spell): return spell.id)

func roster() -> void:
	var files := Array(ResourceLoader.list_directory(FOLDER)).filter(func(file): return file.ends_with("_spell.tres"))
	check(names(Talents.SPELLS) == IDS, "名册的 id 或次序与约定不符：%s" % [names(Talents.SPELLS)])
	check(files.size() == Talents.SPELLS.size(), "player/ 下有 %d 份法术文件，名册有 %d 个" % [files.size(), Talents.SPELLS.size()])
	for file in files:
		check(load(FOLDER + file) in Talents.SPELLS, file + " 不在名册里")
	var tables := [Talents.BASICS, Talents.OPTIONS, Talents.SPELLS, Card.SpellCues, Strip.SpellBuffs, Fx.TINT]
	check(tables.all(func(table): return table.is_read_only()), "法术名单、台词标识与底色表应只读：%s" % [tables.map(func(table): return table.is_read_only())])
	var tints := {}
	var blank := Talents.Spell.new()
	for spell in Talents.SPELLS:
		for field: String in COMMON + NEEDS.get(spell.id, []):
			check(spell.get(field) != blank.get(field), "%s 没有写 %s，或字段名拼错" % [spell.resource_path.get_file(), field])
		check((spell.symbol in Face.Glyphs) != (spell.artwork != null), spell.id + " 的图标应为现有符号或单独素材之一")
		# The last hit must be immune. Otherwise enemies can be stunned forever.
		check(spell.stun_seconds.is_empty() or spell.stun_seconds.back() == 0.0, spell.id + " 的 stun_seconds 末项应为 0")
		check(spell.voice.is_empty() or ResourceLoader.exists("res://factory/audio/albion/reaction/%s/01.wav" % spell.voice), spell.id + " 的台词没有录音")
		# Flashes are drawn by effect, so spells sharing an effect must agree on its colour.
		check(tints.get_or_add(spell.effect, spell.tint) == spell.tint, spell.id + " 与同效果的法术底色不同")

func strings(value, found: PackedStringArray) -> void:
	if value is Dictionary:
		for key in value: strings(value[key], found)
	elif value is Array:
		for item in value: strings(item, found)
	elif value is String: found.append(value)

func placeholders() -> void:
	var digits := RegEx.create_from_string("[0-9０-９]")
	for spell in Talents.SPELLS:
		for template: String in [spell.hint, spell.brief, spell.status_text]:
			check(digits.search(template) == null, "%s 的说明手写了数字：%s" % [spell.id, template])
	var shown := PackedStringArray()
	for touch in [false, true]:
		for page in Guide.Page.values(): strings(Guide.entries(page, touch), shown)
	var magic = stage.perception.magic_hud
	for spell in magic.buttons:
		magic._spell_hint(spell, magic.readouts[spell])
		shown.append(magic.buttons[spell].accessibility_description)
	var strip = stage.get_node("Overlay/Location/BodyInspector").effects
	for i in range(strip.first_spell, strip.first_skill):
		strip.named = i
		strip.shown_count = -1
		strip._update_caption()
		shown.append(strip.caption.text)
	strip.named = -1
	for rank in 4:
		p.build.skills = {&"blade": rank, &"projection": rank} if rank else {}
		for spell in Talents.OPTIONS: shown.append(p.build.spell_hint(spell))
	p.build.skills = {}
	for line in shown:
		check(not line.contains("{") and not line.contains("}") and not line.contains("%d"), "界面出现未填的占位符：" + line)

func saved_ids() -> void:
	var order := ["blink_spell", "calm_spell", "blade_spell"]
	var paths := order.map(func(id): return FOLDER + id + ".tres")
	check(names(Talents.spells_from_ids(order)) == order, "新写法读不回")
	check(names(Talents.spells_from_ids(paths)) == order, "旧的路径写法读不回")
	check(names(Talents.spells_from_ids(["none_spell", FOLDER + "none_spell.tres", "", 7, "calm_spell"])) == ["calm_spell"], "不认识的 id 应跳过")
	check(names(Talents.spells_from_ids(["calm_spell", FOLDER + "calm_spell.tres"])) == ["calm_spell"], "重复的法术应只留一个")
	var timers := {"blink_spell": 9.0, "shared:calm_spell": 2.0, "telekinesis": 1.0, "blink_damage": 3.0}
	for prefix in ["", FOLDER]:
		var tail := ".tres" if prefix else ""
		p.spell_cooldowns = {prefix + "blink_spell" + tail: 9.0, "shared:" + prefix + "calm_spell" + tail: 2.0, "telekinesis": 1.0, "blink_damage": 3.0}
		check(p.spell_cooldowns == timers, "冷却记录读回后不一致：%s" % p.spell_cooldowns)
	for id in ["calm_spell", "shared:calm_spell"]:
		p.spell_cooldowns = {id: 5.0}
		p.delay_active_spells(2.0)
		check(p.spell_cooldowns == {id: 7.0}, "延长冷却没有作用于 " + id)
	# A finished cast leaves a cooldown to save. The second one is still chanting.
	cast(Talents.MUSCLE)
	p.cast_spell(Talents.CALM)
	var data: Dictionary = stage.RunState.capture(stage)
	check(data.build.spells == names(p.build.loadout) and data.cast.spell == "calm_spell", "局内存档没有改记 id")
	var timed: Dictionary = data.actor.values.spell_cooldowns
	check(timed.has(Talents.MUSCLE.id) and not str([data.build, data.cast, timed]).contains("res://"), "局内存档仍写着文件路径，或冷却没有记下：%s" % timed)
	# The cost already paid must come back even when the spell itself cannot.
	for saved in ["calm_spell", FOLDER + "calm_spell.tres", "none_spell", "", 7, null]:
		p.casting = null
		p._paid_mana = 0
		data.cast.spell = saved
		stage.RunState._restore_actions(stage, data, null)
		check(p.casting == (Talents.CALM if str(saved).contains("calm") else null) and p._paid_mana == Talents.CALM.mana_cost, "施放中的法术记为 %s 时，读档结果不对" % [saved])
	p.casting = Talents.CALM
	p.cancel_cast()
	# Older saves started this cooldown during the effect. It now starts afterwards.
	p.pleasure.calm(5.0, 0.2)
	data = stage.RunState.capture(stage)
	data.actor.values.spell_cooldowns = {FOLDER + "calm_spell.tres": 9.0, FOLDER + "blade_spell.tres": 4.0}
	stage.RunState._restore_actor(p, data.actor)
	check(p.pleasure.calm_left == 5.0 and p.spell_cooldowns == {"blade_spell": 4.0}, "净心咒生效中的旧存档，冷却应等效果结束再开始：%s" % p.spell_cooldowns)
	p.pleasure.calm_left = 0.0
	p.spell_cooldowns.clear()

# Changes one field, then reads the effect and every text that quotes it.
# shown overrides the number expected in the text, for text that quotes more than the field.
func edited(spell, field: String, value, effect: Callable, texts: Callable, shown := "") -> void:
	var kept = spell.get(field)
	if shown.is_empty(): shown = str(value).trim_suffix(".0")
	for text: String in texts.call(): check(not text.contains(shown), "%s.%s 的试验值 %s 改之前就在说明里" % [spell.id, field, shown])
	spell.set(field, value)
	check(effect.call(), "%s.%s 改了，实际效果没有跟着变" % [spell.id, field])
	for text: String in texts.call():
		check(text.contains(shown), "%s.%s 改了，说明没有跟着变：%s" % [spell.id, field, text])
	spell.set(field, kept)

func cast(spell) -> void:
	p.mana = p.mana_limit
	p.spell_cooldowns.clear()
	p.cast_spell(spell)
	if p.casting: p._advance_cast(100.0)

func speech_cards() -> void:
	var spoken := Talents.SPELLS.filter(func(spell): return spell.voice).map(func(spell): return spell.voice)
	# An empty cue is an ordinary line. A spell without its own line must not claim it.
	for cue: StringName in [&""] + Barks.EVENT_LINES.keys() + Barks.MOMENTS.keys():
		var family := StringName(String(cue).trim_suffix("_muffled"))
		var expected := family == &"chant" or family in spoken
		var card = Card.new()
		card.voice_cue = cue
		card.speech = "测试"
		card.compose([] as Array[Texture2D], false, 400)
		check(card.magic == expected and (card.accent == Card.SpellAccent) == expected, "台词 %s 的字卡%s法术底色" % [cue, "应为" if expected else "不应为"])
		card.free()

func single_source() -> void:
	var magic = stage.perception.magic_hud
	var encounter = stage.get_node("PatrolEncounter")
	var page := func(spell): return Guide.entries(Guide.Page.SPELLS).filter(func(row): return row.title == spell.resource_name)[0]
	var both := func(spell): return [p.build.spell_hint(spell), page.call(spell).sections["效果"]]
	for spell in Talents.SPELLS:
		check((page.call(spell).facts["移动施法"] == "瞬发") == (p.cast_seconds(spell) == 0.0), spell.id + " 的图鉴写法与实际咏唱时长不符")
	edited(Talents.INVISIBLE, "duration", 21.0, func(): cast(Talents.INVISIBLE); return p.invisible_left == 21.0, both.bind(Talents.INVISIBLE))
	p.invisible_left = 0.0
	edited(Talents.MUSCLE, "uses", 7, func(): cast(Talents.MUSCLE); return p.muscle_uses == 7, both.bind(Talents.MUSCLE))
	p.muscle_active = true
	var plain: int = p.dexterity_at(&"wrist") - Talents.MUSCLE.bonus
	edited(Talents.MUSCLE, "bonus", 6, func(): return p.dexterity_at(&"wrist") == plain + 6, both.bind(Talents.MUSCLE))
	p.muscle_active = false
	# A charge spell's bar is full on the tick it is cast, counted in charges rather than seconds.
	cast(Talents.MUSCLE)
	magic._process(0)
	var muscle_slot = magic.buttons[Talents.MUSCLE]
	check(muscle_slot._remaining == muscle_slot._full, "刚施放的力量术，法术栏剩余条应满格")
	edited(Talents.CALM, "duration", 13.0, func(): cast(Talents.CALM); return p.pleasure.calm_left == 13.0, func(): return both.call(Talents.CALM) + [magic._effect(Talents.CALM)])
	# This cooldown starts when the effect ends.
	edited(Talents.CALM, "cooldown", 33.0, func():
		cast(Talents.CALM)
		p.advance_condition(p.pleasure.calm_left)
		return is_equal_approx(p.cooldown_left(Talents.CALM), p.spell_duration(Talents.CALM)), func(): return [page.call(Talents.CALM).facts["冷却"]])
	# After the whole duration, only the field's retained share is left, not its complement.
	p.pleasure.value = 50.0
	cast(Talents.CALM)
	p.advance_condition(Talents.CALM.duration)
	check(is_equal_approx(p.pleasure.value, 50.0 * Talents.CALM.retain), "净心咒结束后应剩施法前快感的 %d%%" % roundi(Talents.CALM.retain * 100))
	edited(Talents.DECOY, "duration", 77.0, func(): return encounter.decoy_duration() == 77.0, both.bind(Talents.DECOY))
	# With the skill, the hint quotes the field plus the skill's own seconds.
	p.build.skills = {&"projection": 1}
	edited(Talents.DECOY, "duration", 77.0, func(): return encounter.decoy_duration() == 107.0, func(): return [p.build.spell_hint(Talents.DECOY)], "107")
	p.build.skills = {}
	edited(Talents.BLINK, "reach", 2.5, func(): return stage.spell_reach(Talents.BLINK) == 100.0, both.bind(Talents.BLINK))
	edited(Talents.BLADE, "uses", 17, func(): return p.blade_limit() == 17 and p.make_magic_knife().maximum_uses == 17, func(): return both.call(Talents.BLADE) + [magic._effect(Talents.BLADE), str(Guide.entries(Guide.Page.HELP))])
	# Every rank of the skill quotes the same uses as the spell field.
	for rank in [1,2,3]:
		p.build.skills = {&"blade": rank}
		edited(Talents.BLADE, "uses", 17, func(): return p.blade_limit() == 17 + mini(2,rank), func(): return [Talents.Skills.rank_effect(&"blade", rank)], str(17 + mini(2,rank)))
	p.build.skills = {}
	edited(Talents.BOLT, "damage", 9, func(): return p.bolt_damage(0.0) == 9, func(): return [magic._effect(Talents.BOLT)])
	var unit = encounter.enemies[0]
	unit.global_position = p.global_position + Vector2(6, 0)
	unit.health = 60
	edited(Talents.BURST, "damage", 23, func(): stage._burst(p.global_position); return unit.health == 37, func(): return [])
	edited(Talents.DAZZLE, "resist_seconds", 19.0, func(): unit.dazzle(); return unit.dazzle_left == 19.0, both.bind(Talents.DAZZLE))

func burst_mana_feedback() -> void:
	var feedback = stage.perception.hud.value_feedback
	p.build.skills = {&"charged_burst":1}
	p.spell_cooldowns.clear()
	p.sage_ready = true
	p.mana = 100.0
	p.mana_clock = 0.0
	p.mana_stored = 10.0
	p.set_mana_refill_limit(100.0)
	feedback.changes.clear()
	p.cast_spell(Talents.BURST)
	var peak := 0
	for tick in 120:
		p._refill_mana(1.0 / 60.0)
		p._advance_cast(1.0 / 60.0)
		feedback._process(1.0 / 60.0)
		peak = maxi(peak, feedback.changes.size())
	check(peak == 2 and feedback.changes.size() == 2, "魔力池回补与蓄力扣魔各占一行")
	if feedback.changes.size() == 2:
		check(is_equal_approx(feedback.changes[0].amount, -28.0) and is_equal_approx(feedback.changes[1].amount, 10.0), "魔力飘字分别累计收支")
	check(is_equal_approx(p.mana, 82.0) and is_zero_approx(p.mana_stored), "合并飘字不影响实际扣魔与回补")
	p.cancel_cast()
	feedback._process(feedback.MERGE_GAP + 0.01)
	p.mana -= 5.0
	check(feedback.changes.size() == 2 and feedback.changes.back().amount == -5.0, "间隔后重新计数，不叠加旧的消耗")
	feedback._process(feedback.LIFETIME)
	check(feedback.changes.is_empty(), "停止收支后飘字正常消失")

func charged_burst() -> void:
	var hud = stage.perception.magic_hud
	var spell := Talents.BURST
	var unit = stage.get_node("PatrolEncounter").enemies[0]
	var radius: float = stage.spell_reach(spell)
	var point: Vector2 = p.global_position
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = hud.Keys.spell_codes[hud.buttons[spell].get_index()]
	var hits := []
	p.burst_at.connect(func(at, charge): hits.append([at, charge]))
	for rank in [1,2,3]:
		p.build.skills = {&"charged_burst":rank}
		p.spell_cooldowns.clear()
		p.mana = 100.0
		p.sage_ready = true
		var duration: float = [0,10,5,3][rank]
		var cost: int = 10 if rank == 1 else 5
		unit.health = 200
		unit.global_position = point + Vector2(6,0)
		p.cast_spell(spell)
		check(p.charging_burst() and p.cast_windup_seconds(spell) == duration and p.mana == 100-cost, "蓄力开始 %d" % rank)
		p._advance_cast(duration * 0.5)
		stage._update_area_preview()
		check(is_equal_approx(p.mana,100.0-cost*5.5) and p.cast_progress == 0.5, "连续扣魔 %d" % rank)
		check(not stage.area_aim.visible and not stage.aimed_spell, "按住时不选点")
		p._advance_cast(duration * 0.5)
		check(unit.health == 200 and hits.size() == rank - 1, "蓄满不自动引爆")
		if rank == 3:
			stage._update_area_preview()
			check(not p.casting and not p.busy_for_spell() and not p.ready_burst.is_empty(), "三级满蓄结束施法")
			check(stage.aimed_spell == spell and stage.area_aim.framed and is_equal_approx(stage.area_aim.radius, radius * 2.0), "三级满三秒自动进入瞄准，半径翻倍")
			p.cast_spell(spell)
			check(p.mana == 50.0 and p.cooldown_left(spell) == 0.0, "持续按住不再耗魔或提前冷却")
			p._land_fall(p.Posture.SUPINE, false)
			p.confirm_burst(point)
			stage._update_area_preview()
			check(not stage.aimed_spell and not p.ready_burst.is_empty() and hits.size() == 2, "倒地期间保留满蓄但不能释放")
			var saved: Dictionary = stage.RunState.capture(stage)
			p.discard_ready_burst()
			stage.RunState._restore_actor(p, saved.actor)
			p.bounce_left = 0.0
			stage._update_area_preview()
			check(stage.aimed_spell == spell and not p.casting and not saved.has("cast"), "读档后恢复满蓄瞄准")
		else:
			check(p.burst_capped and not p.burst_aiming and not stage.aimed_spell, "一二级满蓄仍等待松手")
		p.release_burst()
		stage._update_area_preview()
		check(stage.aimed_spell == spell and stage.area_aim.framed and is_equal_approx(pow(stage.area_aim.radius/radius,2),4.0 if rank == 3 else 1.0), "松开后范围预览 %d" % rank)
		stage._cast_at(point + Vector2(100000,0))
		check(stage.aimed_spell == spell and p.cooldown_left(spell) == 0.0, "无效落点继续等待")
		stage._cast_at(point)
		p.confirm_burst(point)
		check(p.casting == null and p.cooldown_left(spell) > 0 and p.mana == 100-cost*10, "满蓄总耗魔和冷却 %d" % rank)
		check(unit.health == 200 - spell.damage*10 and hits.size() == rank, "满蓄伤害 %d" % rank)
		check(is_equal_approx(pow(stage._burst_radius(1.0)/radius,2),4.0 if rank == 3 else 1.0), "满蓄面积 %d" % rank)
	p.spell_cooldowns.clear()
	p.mana = 20
	p.sage_ready = true
	p.cast_spell(spell)
	p._advance_cast(5.0)
	check(p.mana == 0 and p.burst_capped and not p.burst_aiming and hits.size() == 3, "耗尽时等待松手")
	p.release_burst()
	stage._cast_at(point)
	check(not p.casting and is_equal_approx(hits.back()[1],1.0/3.0), "耗尽只结算已支付的倍率")
	p.spell_cooldowns.clear()
	p.mana = 100
	p.sage_ready = true
	hud._process(0.0)
	hud._unhandled_key_input(key)
	check(p.charging_burst() and not stage.aimed_spell, "快捷键直接蓄力")
	if p.casting:
		p._advance_cast(1.5)
		hud._process(0.0)
		var other := InputEventKey.new()
		other.keycode = KEY_SPACE
		hud._input(other)
		check(not stage.aimed_spell, "其他按键松开不影响蓄力")
		key.pressed = false
		hud._input(key)
		p._advance_cast(5.0)
		stage._update_area_preview()
		check(stage.aimed_spell == spell and hits.size() == 4 and p.cast_progress == 0.5 and p.mana == 72.5, "松键冻结倍率和费用")
		check(is_equal_approx(pow(stage.area_aim.radius/radius,2),2.5), "三级半蓄预览面积")
		var data: Dictionary = stage.RunState.capture(stage)
		stage._cancel_aim()
		check(not p.casting and hits.size() == 4, "取消选点不造成伤害")
		stage.RunState._restore_actions(stage,data,null)
		check(stage.aimed_spell == spell and p.burst_aiming, "读档恢复已支付的选点状态")
		stage._cast_at(point)
		check(not p.casting and hits.size() == 5 and hits.back() == [point,0.5] and p.mana == 72.5, "点击指定位置后只引爆一次")
		key.pressed = true
	p.spell_cooldowns.clear()
	p.mana = 100.0
	p.sage_ready = true
	p.cast_spell(spell)
	p._advance_cast(2.9)
	p._land_fall(p.Posture.SUPINE, false)
	p.bounce_left = 0.0
	stage._update_area_preview()
	check(not p.casting and not stage.aimed_spell and p.ready_burst.is_empty(), "三级未蓄满时倒地仍然打断")
	p.mana = 100.0
	p.cast_spell(spell)
	p._advance_cast(3.0)
	p.pleasure.gain(p.pleasure.maximum)
	p.bounce_left = 0.0
	stage._update_area_preview()
	p.confirm_burst(point)
	check(p.pleasure.lock_left > 0.0 and not stage.aimed_spell and not p.ready_burst.is_empty() and hits.size() == 5, "高潮期间隐藏满蓄且禁止释放")
	p.pleasure.lock_left = 0.0
	p.mana = 0.0
	stage._update_area_preview()
	check(stage.aimed_spell == spell and not p.casting, "高潮结束后无需再次吟唱")
	stage._cast_at(point)
	p.confirm_burst(point)
	check(p.ready_burst.is_empty() and hits.size() == 6 and hits.back() == [point,1.0] and p.mana == 0.0, "满蓄只能释放一次且不再耗魔")
	p.mana = 100.0
	p.build.skills = {}
	p.spell_cooldowns.clear()
	hud._process(0.0)
	hud._unhandled_key_input(key)
	check(stage.aimed_spell == spell and not p.casting, "未装备时保留原有选点操作")

func run() -> void:
	roster()
	stage = load(ProjectSettings.get_setting_with_override("application/run/play_scene")).instantiate()
	p = stage.get_node("Player")
	p.debug_all_spells = false
	p.build.points = Vector3i(0, 0, 10)
	p.build.skills = {}
	p.build.loadout.assign(Talents.OPTIONS)
	root.add_child(stage)
	current_scene = stage
	await physics_frame
	stage.process_mode = Node.PROCESS_MODE_DISABLED
	for slot in p.body._worn.keys(): p.body._remove_binding(slot)
	p.pleasure.value = 0.0
	placeholders()
	saved_ids()
	speech_cards()
	single_source()
	burst_mana_feedback()
	charged_burst()
	stage.queue_free()
	await process_frame
	print("SPELLS ", checks, " checks ", failures, " failures")
	quit(int(failures > 0))
