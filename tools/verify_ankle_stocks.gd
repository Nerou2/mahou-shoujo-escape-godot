extends "res://tools/verify_touch.gd"

const Rules := preload("res://factory/alert_rules.gd")
const Slots := preload("res://factory/save_slots.gd")
const Loot := preload("res://factory_loot.gd")
const Actor := preload("res://player/player.gd")
const Binding := Rules.Binding
const Kind := Binding.Kind
const Feet := Actor.Inventory.Slot.FEET
const Ankle := &"ankle"
const Suit := Binding.SUIT_FRONT
const Stocks := Kind.ANKLE_STOCKS
const Portrait := preload("res://factory/portrait_panel.gd")

# Exercise the renderer with a stale ankle lookup without installing incompatible gear.
class StaleAnkle extends Rules.Body:
	var previous: Binding

	func binding_at(slot: StringName) -> Binding:
		return previous if previous and slot == &"ankle" else super.binding_at(slot)

func _check_portrait(panel: Portrait, body: Rules.Body) -> void:
	var stale := StaleAnkle.new()
	stale.previous = Binding.new(Stocks)
	panel.show_equipment(stale)
	check(panel.figure.texture == Portrait.UnboundArt and not panel.ankle_stocks.surface.texture, "unbound canvas rejects stale stocks")
	body.equip_binding(Ankle,Stocks)
	check(panel.figure.texture == Portrait.BaseArt and panel.ankle_stocks.surface.texture != null, "ordinary front shows stocks")
	body.equip_binding(&"eyes",Kind.BLINDFOLD)
	body.fit_iron_suit()
	check(panel.figure.texture == Portrait.SuitIIArt and not panel.ankle_stocks.surface.texture, "forced type II fitting clears stocks")
	check(panel.blindfold.visible and panel.blindfold.texture == preload("res://factory/art/suit_ii_blindfold.png"), "type II keeps its own blindfold")
	stale.previous = null
	stale.equip_binding(Suit,Kind.LATEX_SUIT_II)
	stale.previous = Binding.new(Stocks)
	panel.show_equipment(stale)
	check(panel.figure.texture == Portrait.SuitIIArt and not panel.ankle_stocks.surface.texture, "type II canvas rejects stale stocks")
	stale.free()
	body.remove_binding(Suit)
	body.remove_binding(&"eyes")
	check(panel.figure.texture == Portrait.UnboundArt and not panel.ankle_stocks.surface.texture, "unbound after removing type II")

func _rolls() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8806
	var rules := Rules.new()
	for points in [0, 19, 20, 40, 69, 70, 99, 100]:
		rules.value = points
		var count := 0
		var other := Kind.SHORT_ANKLE_SHACKLES if points < 70 else Kind.ANKLE_SHACKLES
		for i in 2000:
			var drawn := rules._ankle_shackle(rng)
			if drawn == Stocks: count += 1
			elif drawn != other: check(false, "wrong shackle at alert %d" % points)
		check(absi(count - 1000) < 100, "half of ankle shackles at alert %d" % points)
	var variants := {}
	for i in 32:
		var body := Rules.Body.new()
		root.add_child(body)
		rules.apply_uniform(body, rng)
		check(body.is_worn(Suit) and not body.wearing_stocks, "full uniform reserves suit")
		if body.is_worn(Suit): variants[body.binding_at(Suit).kind] = true
		body.free()
	check(variants.keys() == [Kind.LATEX_SUIT], "full alert reserves type I only")

func _travel(p: Actor, kind: int, pose: Actor.Posture) -> Vector2:
	var origin := p.position
	p.body.equip_binding(Ankle,kind)
	check(p.body.binding_at(Ankle).kind == kind, "correct ankle variant for motion")
	p.apply_fitted_posture(pose,origin)
	p.marker.rotation = 0.0
	p.stamina = 70.0
	p.set_touch_axis(Vector2.UP,false)
	for tick in 5: p._update_motion(1.0/60.0)
	p.set_touch_axis(Vector2.ZERO,false)
	var result := Vector2(p.position.distance_to(origin),70.0 - p.stamina)
	p.step.cooldown = 0.0
	p.position = origin
	check(p.body.unlock(Ankle), "remove ankle variant after motion")
	return result

func _turn(p: Actor, drag: bool) -> float:
	var origin := p.global_position
	p.marker.rotation = 0.0
	if drag:
		p.begin_grip(origin + Vector2.UP * 12.0, func(_motion): pass)
		p.begin_handle_drag(func(_offset): return p.global_position, Vector2.RIGHT, func(_offset): return PI/2)
	else:
		p.set_touch_axis(Vector2.RIGHT,false)
	p._update_motion(1.0/60.0)
	if drag: p.end_grip()
	else: p.set_touch_axis(Vector2.ZERO,false)
	var angle := p.marker.rotation
	p.marker.rotation = 0.0
	p.global_position = origin
	return angle

func run() -> void:
	_rolls()
	change_scene_to_file(Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var p: Actor = current_scene.player
	var b := p.body
	_check_portrait(current_scene.get_node("Overlay/Location").console.portrait,b)
	p.strength = 5
	var leap := p.hop_distance()
	b.equip_binding(Ankle,Kind.ANKLE_SHACKLES)
	check(p.strength == 4, "ordinary ankle shackles still reduce strength")
	var speed := p.movement_speed(true,100.0)
	var steering := _turn(p,false)
	var swivel := _turn(p,true)
	var cost := p._hop_cost(false)
	b.unlock(Ankle)
	var key := Loot.restraint_key()
	check(p.inventory.receive(key,Feet,p.held_height(Feet)), "feet available before fitting")
	b.equip_binding(Ankle,Stocks)
	check(b.wearing_stocks and bool(b.trait_of("ankles_together")) and p.strength == 5 and p.stamina_limit == 125, "stocks preserve strength and stamina limit")
	check(p.inventory.slot_enabled(Feet) and p.inventory.remove_at(Feet) == key, "stocks preserve held foot item")
	check(p.inventory.receive(key,Feet,p.held_height(Feet)), "feet can receive items while wearing stocks")
	p.inventory.remove_at(Feet)
	check(steering > 0 and is_equal_approx(_turn(p,false),steering*0.75), "stocks reduce steering speed")
	check(swivel > 0 and is_equal_approx(_turn(p,true),swivel*0.75), "stocks reduce handle swivel speed")
	check(is_equal_approx(p.movement_speed(true,100.0),speed*0.75), "walk speed")
	check(is_equal_approx(p.hop_distance(),leap*0.75) and is_equal_approx(p._hop_cost(false),cost*1.25), "hop distance and stamina")
	b.equip_binding(&"footwear",Kind.HIGH_HEELS)
	check(b.wearing_stocks and b.wearing_heels and not p.inventory.slot_enabled(Feet), "heels still block feet with stocks")
	b.remove_binding(&"footwear")
	check(p.inventory.slot_enabled(Feet), "removing heels restores feet while wearing stocks")
	for suit in [Kind.LATEX_SUIT, Kind.LATEX_SUIT_II]:
		var stored := b.inspection_snapshot()
		b.equip_binding(Suit,suit)
		check(not b.is_worn(Suit) and b.wearing_stocks, "stocks exclude suit")
		check(b.unlock(Ankle) and p.inventory.slot_enabled(Feet) and p.strength == 5, "unlock leaves feet and strength unchanged")
		b.equip_binding(Suit,suit)
		var outfit := b.inspection_snapshot()
		b.equip_binding(Ankle,Stocks)
		b.restore_missing(stored)
		check(b.is_worn(Suit) and not b.is_worn(Ankle), "suit excludes stocks including inspection")
		var invalid := State.capture(current_scene)
		b.remove_binding(Suit)
		b.restore_missing(stored)
		invalid.actor.wear[Ankle] = State.capture(current_scene).actor.wear[Ankle]
		check(not Slots._can_restore(invalid), "invalid combined save")
		b.restore_missing(outfit)
		check(not b.is_worn(Suit) and b.wearing_stocks, "inspection preserves stocks")
	check(b.unlock(Ankle), "remove restored stocks")
	check(is_equal_approx(_turn(p,false),steering), "turn rate recovers on unlock")
	for pose in [Actor.Posture.CROUCHING,Actor.Posture.SITTING,Actor.Posture.SUPINE]:
		var baseline := _travel(p,Kind.ANKLE_SHACKLES,pose)
		var measured := _travel(p,Stocks,pose)
		check(baseline.x > 0 and absf(measured.x - baseline.x*0.75) < 0.01, "travel %s vs %s" % [measured, baseline])
		check(baseline.y > 0 and absf(measured.y - baseline.y*1.25) < 0.001, "drain %s vs %s" % [measured, baseline])
	unload_current_scene()
	await process_frame
	print("ANKLE STOCKS ",checks," checks ",errors," errors")
	quit(int(errors > 0))
