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
	"remote_spell": ["conditions", "effect", "slot_cost", "brief", "aim_prompt", "voice", "remote_factor", "remote_per_metre"],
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
	data.actor.values.erase("sage_cooldowns")
	p.sage_cooldowns[Talents.CALM.id] = true
	data.actor.values.vibration_pause_left = 0.15
	data.actor.values.qte_input_left = 0.1
	data.actor.values.qte_interrupt_left = 1.2
	stage.RunState._restore_actor(p, data.actor)
	check(p.sage_cooldowns.is_empty(), "旧存档不应继承上一次施法的大贤者冷却")
	check(not p.vibration_pause_left and not p.qte_input_left and not p.qte_interrupt_left, "净心咒生效中的旧存档不应保留震动停顿或松手冷却")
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
	for slot in p.body._worn.keys(): p.body.remove_binding(slot)
	p.pleasure.value = 0.0
	placeholders()
	saved_ids()
	speech_cards()
	single_source()
	stage.queue_free()
	await process_frame
	print("SPELLS ", checks, " checks ", failures, " failures")
	quit(int(failures > 0))
