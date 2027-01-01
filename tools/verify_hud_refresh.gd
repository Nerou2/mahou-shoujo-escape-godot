extends SceneTree

var errors := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error("HUD refresh: " + label)

# 在身拘束具的收尾：经公开方法改完，缓存已是最新，再重算一次什么都不变；发的信号按改动性质。
const B := preload("res://player/restraint.gd")
const Terms := preload("res://factory/terms.gd")
const Method := B.Method
const Magnet := preload("res://factory/magnet_hook.gd")
const Hook := preload("res://pixel_top/thin_hook.gd")
const K9 := preload("res://mods/k9/distribution.gd")
const K9Terms := preload("res://mods/k9/k9_terms.gd")
const CACHED := ["_blinded", "_hands_bound", "restraint_count", "worn_restraints", "leg_pieces", "upper_rope",
	"upper_back_method", "_ankles_together", "impairment_sources", "forefoot_binding_count", "_feet_bound", "_leg_bound",
	"hand_capacity", "palm_finger_count", "arm_impairment", "_arm_bound", "active_effects",
	"_has_wet_ropes"]
var body
var actor
var heard := ""

func bare(family := B.Family.LEATHER) -> void:
	body._worn.clear()
	body.active_gear.clear()
	body._timed_gear.clear()
	body.miracle_rank = 0
	body.primary_family = family
	body.settle_equipment()

func wear(slot: StringName, kind: int, fit := 0.0) -> void:
	body.equip_binding(slot, kind, false, false, false, false, fit)
	check(body.binding_at(slot) != null, "setup: wear %s %d" % [slot, kind])

# 缓存的每一项，加上现读的派生值和每件在身实物上收尾会写的字段。
func snapshot() -> Array:
	var out := []
	for key in CACHED:
		var value = body.get(key)
		out.append(value.duplicate() if value is Array else value)
	out.append([body.has_wet_ropes(), body.movement_penalty(true), body.trait_of("leg_bound"), body.impairment_at(&"wrist"), body.impairment_at(&"ankle"), body.stamina_cost_factor])
	for slot in body._worn:
		var item = body._worn[slot]
		var gear = body.active_gear.get(item)
		out.append([slot, item.kind, item.has_lock, item.zipper_open, item.level, item.dildo_gag, item.durability,
			item.slip_durability, item.wet_left, is_instance_valid(item.assist_hook), item.plug_open, item.bag_strap,
			[gear.stamina_interval, gear.spent] if gear else null])
	return out

# 走一次公开入口，核对收尾：缓存已是最新；signals 按次序比（E 为 equipment_changed，D 为 durability_changed），
# 写 * 开头只要求出现过，留空不核对。changed 为 false 时允许这次什么都没改（连续配发、变身里的某些步骤）。
func settles(label: String, signals: String, act: Callable, changed := true) -> void:
	var before := snapshot()
	heard = ""
	act.call()
	var got := heard
	var left := snapshot()
	if changed: check(before != left, label + ": the change happened")
	body._recompute_equipment()
	check(snapshot() == left, label + ": cache is current")
	if signals.begins_with("*"):
		check(got.contains(signals.substr(1)), "%s: signals %s" % [label, got])
	elif not signals.is_empty():
		check(got == signals, "%s: signals %s, expected %s" % [label, got, signals])

func settlement() -> void:
	bare()
	settles("wear", "E", func(): body.equip_binding(&"wrist", B.Kind.BELT))
	settles("lock", "E", func(): body.add_lock(&"wrist"))
	settles("unlock", "E", func(): body.unlock(&"wrist"))
	settles("upgrade", "E", func(): body.upgrade_site(&"wrist", 4))
	settles("preset", "E", func(): body.apply_belt_preset(false, false))
	settles("padlock", "E", func(): body.padlock([body.binding_at(&"wrist")] as Array[B]))
	settles("take off a locked piece's replacement", "E", func():
		body.binding_at(&"wrist").has_lock = false
		body.take_off(&"wrist"))
	wear(&"wrist", B.Kind.HANDCUFFS)
	body.add_lock(&"wrist")
	settles("unlock drops the cuffs", "E", func(): body.unlock(&"wrist"))
	bare()
	wear(&"mouth", B.Kind.HARNESS_GAG)
	settles("swap the mouthpiece", "E", func(): body.equip_binding(&"mouth", B.Kind.HARNESS_GAG, true))
	bare()
	wear(&"mouth", B.Kind.HARNESS_GAG)
	wear(B.MUZZLE, B.Kind.MUZZLE, 0.6)
	settles("wear that keeps the summary", "D", func(): body.fit_site(&"mouth", 0.8))
	settles("muzzle loses its grip on breathing", "ED", func(): body.fit_site(B.MUZZLE, 0.2))
	bare()
	wear(&"ankle", B.Kind.LEATHER_ANKLE_CUFFS, 0.9)
	settles("ankles drawn together", "ED", func(): body.fit_site(&"ankle", 1.2))
	settles("ankles stay together", "D", func(): body.fit_site(&"ankle", 1.1))
	settles("ankles released at initial fit", "ED", func(): body.fit_site(&"ankle", 1.0))
	check(body.trait_of("feet_bound") == 0 and not (body.trait_of("ankles_together") > 0 and body.forefoot_binding_count == 0), "ankle threshold restores movement")
	body.miracle_rank = 1
	body.settle_equipment()
	settles("ankle fit while transformed", "D", func(): body.fit_site(&"ankle", 1.2))
	check(body.trait_of("ankles_together") == 0 and body.trait_of("feet_bound") == 0, "transformation masks ankle pressure")
	bare()
	wear(&"neck", B.Kind.COLLAR, 0.5)
	settles("collar starts to press", "ED", func():
		while body.stamina_cost_factor <= 1.0: body.tighten_collar())
	Terms.install({"retighten": 1}, {}, true)
	body.binding_at(&"neck").set_fit(0.6, true)
	body.binding_at(&"neck").max_durability = body.binding_at(&"neck").durability * 1.2
	body.settle_equipment()
	body.miracle_rank = 1
	body.settle_equipment()
	var suspended_fit: float = body.binding_at(&"neck").durability
	body.retighten_one()
	check(body.binding_at(&"neck").durability == suspended_fit, "suspended gear cannot retighten")
	body.miracle_rank = 0
	body.settle_equipment()
	settles("legacy retighten one", "D", func(): body.retighten_one())
	Terms.install({"retighten": 1})
	bare()
	wear(&"wrist", B.Kind.BELT, 0.3)
	settles("initial fit has no player slip", "", func(): body.retighten_one(), false)
	check(Terms.count("retighten") == 0, "initial fit leaves two charges")
	body.advance_loose_escape(&"wrist", Method.SLIP, actor.strength_at, actor.slip_dexterity_at, 0.25, false, true)
	settles("undo actual slip", "D", func(): body.retighten_one())
	Terms.install()
	bare()
	wear(&"wrist", B.Kind.BELT, 1.0)
	body.binding_at(&"wrist").durability *= 0.5
	settles("retighten a site", "D", func(): body.retighten_site(&"wrist"))
	bare()
	wear(&"vagina_outer", B.Kind.CROTCH_BELT, 1.0)
	body.binding_at(&"vagina_outer").durability *= 0.5
	settles("retighten tension", "D", func(): body.retighten_tension())
	settles("reinforce", "E", func(): body.reinforce_all())
	bare()
	wear(&"wrist", B.Kind.BELT)
	settles("cut", "D", func(): body.apply_tool(&"wrist", Method.CUT, 0.05))
	settles("cut through", "E", func(): body.apply_tool(&"wrist", Method.CUT, 1.0))
	wear(&"thigh_root", B.Kind.BELT)
	settles("thigh storage", "D", func(): body.set_thigh_load(1))
	bare()
	settles("beads", "E", func(): body.equip_beads(3))
	settles("pull beads", "D", func(): body.pull_beads(10.0))
	settles("refill beads", "D", func(): body.refill_beads())
	settles("pull beads out", "E", func(): body.pull_beads(100.0))
	bare(B.Family.ROPE)
	wear(&"ankle", B.Kind.ROPE)
	settles("rope gets wet", "D", func(): body.update_wet_ropes(1.0, func(_point): return true))
	var hook := Node2D.new()
	settles("hook attaches", "D", func():
		body.set_assist_hook(body.binding_at(&"ankle"), hook)
		body.settle_equipment(false))
	settles("hook lets go", "D", func():
		body.set_assist_hook(body.binding_at(&"ankle"), null)
		body.settle_equipment(false))
	hook.free()
	bare()
	wear(&"armbinder", B.Kind.REINFORCED_ARMBINDER)
	settles("zipper behind its band", "D", func(): body.open_zipper(&"armbinder"))
	settles("band off drops the open sleeve", "E", func(): body.take_off(&"armbinder_upper_band"))
	wear(&"armbinder", B.Kind.ARMBINDER)
	settles("zip open", "E", func(): body.open_zipper(&"armbinder"))
	bare()
	wear(B.SUIT_FRONT, B.Kind.LATEX_SUIT)
	settles("open the suit", "E", func(): body.open_zipper(B.SUIT_FRONT))
	settles("iron suit", "E", func(): body.fit_iron_suit())
	settles("pierce", "E", func(): body.pierce_suit(&"fingers"))
	bare()
	settles("egg", "E", func(): body.equip_egg(&"vagina_inner"))
	settles("sample on", "E", func(): body.set_sample_worn(&"eyes", true, B.Kind.BLINDFOLD))
	var kept: Dictionary = body.inspection_snapshot()
	settles("sample off", "E", func(): body.set_sample_worn(&"eyes", false))
	settles("restore what is missing", "E", func(): body.restore_missing(kept))
	bare(B.Family.ROPE)
	settles("upper rope", "E", func(): body.equip_upper_rope(0, B.Upper.Back.JAPANESE))
	settles("straighten", "E", func(): body.straighten_upper_rope())
	settles("remove the rope set", "E", func(): body.remove_upper_rope())
	bare()
	settles("dress a whole set", "E", func(): body.dress(func():
		body.equip_binding(&"wrist", B.Kind.BELT)
		body.equip_binding(&"ankle", B.Kind.BELT)))
	# The detector itself: a write that skips the exit has to show up as a stale cache.
	bare()
	wear(&"ankle", B.Kind.LEATHER_ANKLE_CUFFS, 0.9)
	body.binding_at(&"ankle").set_fit(1.2)
	var stale := snapshot()
	body._recompute_equipment()
	check(snapshot() != stale, "detector: a skipped exit leaves a stale cache")

# 再次抓捕整套配发与变身进出：走场景里的真实入口，每步之后缓存必须已是最新。
func custody_and_transform() -> void:
	var stage := current_scene
	var encounter := stage.get_node("PatrolEncounter")
	encounter.rng.seed = 41
	var recapture := func() -> void: encounter.apply_custody()
	bare()
	wear(&"wrist", B.Kind.BELT)
	for value in [0, 45, 100]:
		encounter.alert.change(value - encounter.alert.value, true)
		settles("recapture at %d" % value, "*E", recapture, false)
	for tier in [1, 2, 3]:
		bare()
		wear(&"wrist", B.Kind.BELT)
		wear(&"eyes", B.Kind.BLINDFOLD)
		body.wear_garter(2)
		actor.build.rank_choices[&"miracle"] = tier
		actor.starlight = 100
		settles("transform %d" % tier, "E", func(): stage.miracle.transform_now(false))
		stage.miracle._end_intro()
		check(body.miracle_rank == tier, "setup: transformed at rank %d" % tier)
		check(body.effective_binding_at(&"wrist") == null and body.restraint_total() == 1, "transform %d: only the garter counts" % tier)
		settles("recapture while transformed %d" % tier, "", recapture, false)
		settles("transform %d ends" % tier, "E", func(): stage.miracle.finish())
	actor.build.rank_choices.erase(&"miracle")

# 换着钢板、姿势和朝向挂磁力钩，直到够得到该部位。
func mount_magnet(slot: StringName) -> Hook:
	var stage := current_scene
	for index in stage.magnet_plates.wall_count:
		var site: Array = stage.magnet_plates.anchors[index]
		for posture in [actor.Posture.CROUCHING, actor.Posture.SITTING, actor.Posture.SUPINE, actor.Posture.STANDING]:
			for turn in [PI, 0.0, PI / 2, -PI / 2]:
				Magnet.clear(stage)
				Magnet.restore(stage, [[index, Hook.Height.LOW if posture in [actor.Posture.SITTING, actor.Posture.SUPINE] else Hook.Height.MEDIUM, 2]])
				var hook: Hook = actor.hook_sources.back()
				actor.apply_fitted_posture(posture, site[0] + site[1] * 13)
				actor.marker.global_rotation = Vector2.DOWN.angle_to(site[1]) + turn
				if hook.available(actor, slot): return hook
	return null

# 磁力钩：挂上、挣扎借力、松开、拉链脱落，走 thin_hook 与 magnet_hook 的实际路径。
func magnet() -> void:
	var stage := current_scene
	bare(B.Family.ROPE)
	var hook: Hook
	# 前面的拖珠会把角色刺激到动弹不得，这里不跑物理帧，手动清掉计时。
	actor.pleasure.lock_left = 0.0
	var caught := &""
	for slot in [&"ankle", &"mid_calf", &"below_knee", &"above_knee", &"mid_thigh", &"mouth", &"eyes", &"wrist"]:
		bare()
		body.equip_binding(slot, -1, false, false, false, false, 0.35)
		if not body.binding_at(slot) or body.binding_at(slot).trait_of("zipper"): continue
		hook = mount_magnet(slot)
		actor.stamina = actor.stamina_limit
		if hook and actor.escape.start(slot, Method.STRUGGLE):
			actor.escape.cancel()
			caught = slot
			break
	check(caught != &"", "setup: magnet in reach of a strap")
	if not caught: return
	settles("magnet hooks a strap", "D", func(): hook.attach(actor, caught))
	check(body.binding_at(caught).assist_hook == hook, "magnet: strap is hooked")
	actor.stamina = actor.stamina_limit
	check(actor.escape.start(caught, Method.STRUGGLE), "magnet struggle starts")
	heard = ""
	for i in 60:
		actor.stamina = actor.stamina_limit
		actor.escape.advance(1.0 / 60.0)
	# 借力次数用完时钩子自己松开，会多发一次耐久信号。
	check(heard.count("D") >= 60 and not heard.contains("E"), "magnet struggle: one second sends only durability changes, got %s" % heard)
	actor.escape.cancel()
	hook = mount_magnet(caught)
	check(hook != null and hook.attach(actor, caught), "magnet: hooks the strap again")
	if not hook: return
	settles("magnet lets the strap go", "D", func(): hook.release())
	Magnet.clear(stage)
	# 拉链脱落会让角色失衡、暂时动弹不得，放在挣扎之后。
	bare()
	wear(&"armbinder", B.Kind.ARMBINDER)
	hook = mount_magnet(&"armbinder")
	check(hook != null, "setup: magnet in reach")
	if not hook: return
	check(hook.quality == Hook.MAGNETIC, "setup: magnetic quality")
	var catch_zipper := func() -> void: check(hook.attach(actor, &"armbinder"), "magnet: attaches to the sleeve")
	settles("magnet catches the zipper", "*D", catch_zipper, false)
	settles("magnet lets the zipper go", "*D", hook.release, false)
	check(actor.zipper_hook == null, "magnet: released")
	check(hook.attach(actor, &"armbinder"), "magnet: attaches again")
	var unzip := func() -> void:
		actor.posture = actor.Posture.STANDING
		hook.posture_settled()
	settles("magnet unzips and drops", "*E", unzip, false)
	check(actor.zipper_hook == null and body.binding_at(&"armbinder") == null, "magnet: sleeve unzipped off")
	Magnet.clear(stage)

# 持续挣扎、滑脱和钩子拖珠每帧只动耐久，不得让听众按装备变化整页重画。
func frequency() -> void:
	var escape = actor.escape
	for row in [["struggle", Method.STRUGGLE], ["slip", Method.SLIP], ["hook drag", -1]]:
		bare()
		if row[1] < 0:
			body.equip_beads(2)
		else:
			wear(&"wrist", B.Kind.BELT, 0.35)
			check(escape.start(&"wrist", row[1]), row[0] + ": starts")
		heard = ""
		for i in 60:
			actor.stamina = actor.stamina_limit
			if row[1] < 0: body.pull_beads(0.5)
			else: escape.advance(1.0 / 60.0)
		check(heard == "D".repeat(60), "%s: one second sends 60 durability and no equipment changes, got %s" % [row[0], heard])
		escape.cancel()

# 感应项圈在脱件通知里同步收紧：此时只发耐久信号，汇总由外层那次收尾发。
func sense_collar() -> void:
	var fit_collar := func() -> B:
		bare()
		wear(&"neck", B.Kind.COLLAR, 0.22)
		var item: B = body.binding_at(&"neck")
		item.charm = B.Charm.SENSE
		return item
	var collar: B = fit_collar.call()
	wear(&"wrist", B.Kind.BELT)
	var before := collar.durability
	var untied := func(_slot: StringName, _item: B, event: StringName) -> void:
		if event == &"untied": heard += "|untied|"
	body.binding_notice.connect(untied)
	settles("sense collar", "D|untied|E", func(): check(body.take_off(&"wrist"), "sense collar: wrist comes off"))
	body.binding_notice.disconnect(untied)
	check(is_equal_approx(collar.durability, before + 5.0), "sense collar: tightened %s -> %s" % [before, collar.durability])
	collar = fit_collar.call()
	wear(&"mouth", B.Kind.BALL_GAG)
	var old_gag: B = body.binding_at(&"mouth")
	before = collar.durability
	Terms.install({K9Terms.KEY: 1})
	var alert = current_scene.get_node("PatrolEncounter").alert
	alert.change(60 - alert.value, true)
	var bare_mouth := [0]
	var watch := func() -> void:
		if not body.binding_at(&"mouth"): bare_mouth[0] += 1
	body.equipment_changed.connect(watch)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	K9.fit(body, alert, rng)
	body.equipment_changed.disconnect(watch)
	Terms.install()
	check(body.binding_at(&"mouth") != null and body.binding_at(&"mouth") != old_gag, "setup: K9 swaps the gag")
	check(collar.durability > before, "setup: the collar reacted to the swap")
	check(bare_mouth[0] == 0, "sense collar: %d equipment changes showed an empty mouth" % bare_mouth[0])

func run() -> void:
	seed(812)
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	actor = current_scene.player
	var sheet = current_scene.get_node("Overlay/Location/BodyInspector")
	var strip = sheet.effects
	var build = actor.build
	build.points = Vector3i(4,5,10)
	build.skills = {&"swift":1}
	strip._refresh()
	check(strip.active_skills == strip.skill_bits.swift, "first loadout")
	for i in 6:
		check(strip.buttons[strip.first_trait+i].visible == (i in [2,4,5]), "trait " + str(i))
	build.skills = {&"focus":1}
	actor.focus_active = false
	strip._refresh()
	check(strip.active_skills == 0, "equal-size replacement clears previous skill")
	actor.focus_active = true
	strip._refresh()
	check(strip.active_skills == strip.skill_bits.focus, "combat start")
	actor.focus_active = false
	strip._refresh()
	check(strip.active_skills == 0, "combat end")
	build.progress.tapes[&"swift"] = 13
	check(build.set_skill(&"focus",false) and build.set_skill(&"swift",true), "swap before next frame")
	strip._refresh()
	check(strip.active_skills == strip.skill_bits.swift, "in-place swap")
	build.points = Vector3i(10,4,5)
	strip._refresh()
	for i in 6:
		check(strip.buttons[strip.first_trait+i].visible == (i in [0,1,4]), "changed trait " + str(i))
	for active in [true,false]:
		actor.muscle_active = active
		for slot in [&"ankle",&"wrist",&"eyes",&"neck"]:
			sheet._select(slot)
			check(sheet.displayed_strength == actor.strength_at(slot), "strength " + slot)
			check(sheet.displayed_dexterity == actor.dexterity_at(slot), "dexterity " + slot)
			check(sheet.strength_readout.last_values.x == actor.personal_strength_at(slot), "personal strength " + slot)
	var stamina = current_scene.get_node("Overlay/Location").console.endurance
	actor.stamina = 0.0
	for row in [[0.0,10.0/actor.stamina_limit],[10.0,0.20],[0.20*actor.stamina_limit,0.35],[0.35*actor.stamina_limit,0.50],[0.5*actor.stamina_limit,0.50]]:
		actor.stamina = row[0]
		check(stamina.warning and is_equal_approx(stamina.threshold,row[1]), "stamina: next threshold uses original marker " + str(row[0]))
		check(stamina.tooltip_text == actor.body.Status.NEXT_RECOVERY[actor.recovery_stage()], "stamina: matching tooltip")
	actor.stamina += 0.01
	check(not stamina.warning and stamina.tooltip_text == stamina.caption, "stamina: original gauge after recovery")
	body = actor.body
	body.equipment_changed.connect(func(): heard += "E")
	body.durability_changed.connect(func(): heard += "D")
	actor.build.points = Vector3i(4,0,0)
	actor.build.skills = {}
	frequency()
	settlement()
	magnet()
	custody_and_transform()
	sense_collar()
	print("HUD REFRESH ",checks," checks ",errors," errors")
	quit(int(errors > 0))
