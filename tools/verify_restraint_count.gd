extends "res://tools/verify_touch.gd"

const Actor := preload("res://player/player.gd")
const PlayerScene := preload("res://player/player.tscn")
const Body := Actor.Body
const Binding := Body.Binding
const Kind := Binding.Kind
const Upper := Binding.Upper
const Suit := Binding.SUIT_FRONT
const Rear := Binding.SUIT_BACK
const Sleeve := &"armbinder"
var actor: Actor
var body: Body

func _expect(count: int, label: String, accessories := 0) -> void:
	var inspected := count + accessories
	check(body.restraint_count == count, "coverage: %s, expected %d, got %d" % [label, count, body.restraint_count])
	check(body.restraint_total() == inspected and Body.inspection_total(body.inspection_snapshot()) == inspected and
			Body.inspection_total(body.inspection_locks()) == inspected, "coverage: live, baseline and decoy agree for " + label)

func _layers() -> void:
	body.equip_binding(Binding.TAPE_HANDS[0])
	_expect(4, "two separate wraps")
	actor.pleasure.value = 10.0
	actor.advance_condition(6.0)
	check(is_equal_approx(actor.pleasure.value, 10.0 - 2.0 / 1.8) and actor.portrait_expression_tier() == 1, "coverage: four sites slow decay and raise expression")
	body.equip_binding(Binding.TAPE_OUTER)
	_expect(6, "outer wrap over both inner wraps")
	actor.advance_condition(1.0)
	check(is_equal_approx(actor.pleasure.value, 10.0 - 2.0 / 1.8 - 2.0 / 2.2) and actor.portrait_expression_tier() == 2, "coverage: six sites immediately update decay and expression")
	body.equip_binding(Sleeve, Kind.REINFORCED_ARMBINDER)
	_expect(17, "reinforced sleeve over all three wraps")
	body.equip_binding(Suit)
	_expect(30, "suit over reinforced sleeve and wraps")
	check(body.add_lock(Suit) and body.add_lock(Rear) and not body.open_zipper(Rear), "coverage: independent sliders")
	_expect(30, "locked sliders")
	check(body.unlock(Rear) and body.open_zipper(Rear), "coverage: open rear zipper")
	_expect(17, "unchanged inner layers")
	check(body.take_off(&"armbinder_wrist_band") and body.take_off(&"shoulder_left"), "coverage: remove wrist band and linked straps")
	_expect(14, "sleeve with upper band")
	check(body.open_zipper(Sleeve), "coverage: open blocked zipper")
	_expect(14, "unzipped sleeve still held by upper band")
	check(body.take_off(&"armbinder_upper_band"), "coverage: release last reinforcement")
	_expect(6, "sleeve and band gone")
	body.set_sample_worn(Binding.TAPE_OUTER, false)
	body.remove_sample_tape_pair()
	body.equip_binding(Sleeve)
	_expect(9, "ordinary sleeve with both straps")
	check(actor.portrait_expression_tier() == 3 and body.take_off(&"shoulder_right"), "coverage: third expression tier and right strap release")
	_expect(7, "ordinary sleeve alone")
	check(body.open_zipper(Sleeve), "coverage: remove sleeve")
	body.equip_binding(Suit)
	_expect(13, "suit alone")
	check(actor.portrait_expression_tier() == 4 and body.open_zipper(Suit), "coverage: last regular expression tier and front zipper")
	_expect(0, "all layers removed")

func _shared_belt() -> void:
	body.equip_binding(&"anus")
	var belt := body.binding_at(&"vagina_outer")
	_expect(2, "shared belt from secondary site")
	var pulses := []
	body.stimulate(0, 3, func(value): pulses.append(value))
	check(belt == body.binding_at(&"anus") and pulses.size() == 1 and body.fall_stimulus() == pulses[0], "coverage: one belt pulse and one fall effect")
	body.equip_binding(&"nipples")
	_expect(3, "shared belt and chest belt")
	body.equip_binding(&"nipples", Kind.TENSION_RING)
	body.equip_egg(&"vagina_inner")
	body.equip_egg(&"anus_inner")
	body.equip_binding(&"footwear")
	_expect(3, "ring and eggs only checked by patrol, shoes excluded", 3)
	check(body.take_off(&"vagina_outer") and not body.is_worn(&"anus"), "coverage: release both aliases")
	_expect(1, "chest belt remains under ring", 3)
	check(body.take_off(&"nipples") and not body.is_worn(&"nipples_outer"), "coverage: belt moves back to inner slot")
	_expect(1, "chest belt returns to inner slot", 2)
	for point in body._worn.keys(): body.take_off(point)
	_expect(0, "all accessories removed")

func _single_sites() -> void:
	for slot in Binding.CUFFS_BY_SLOT:
		for kind in Binding.CUFFS_BY_SLOT[slot]:
			body.equip_binding(slot, kind)
			_expect(1, "cuff " + str(kind))
			body.unlock(slot)
			if body.is_worn(slot): body.take_off(slot)
	for kind in Binding.CHOICES_BY_SLOT[&"mouth"]:
		for variant in [false, true]:
			if variant and not Binding.Traits.row(kind).has("dildo_name"): continue
			body.equip_binding(&"mouth", kind, variant)
			if Binding.Traits.of(kind, "plug_socket"):
				_expect(2, "mouth plug with its separate core")
				body.remove_binding(Binding.PLUG_CORE)
			_expect(1, "mouth " + str(kind))
			body.take_off(&"mouth")
	_expect(0, "no single-site equipment")

func _rope() -> void:
	body.primary_family = Binding.Family.ROPE
	body.equip_binding(&"wrist", Kind.HANDCUFFS)
	check(body.equip_upper_rope(Upper.Front.JAPANESE, Upper.Back.STRAIGHT), "coverage: rope over cuffs")
	body.equip_binding(&"nipples")
	_expect(9, "seven ropes, wrist cuffs and chest rope")
	body.equip_binding(Suit)
	_expect(22, "suit above ropes")
	check(body.open_zipper(Suit) and body.take_off(&"shoulder_left"), "coverage: remove suit and one shoulder")
	_expect(8, "one independent shoulder removed")
	check(body.take_off(&"above_elbow"), "coverage: remove chest anchor")
	_expect(6, "anchor and chest rope released together")
	check(body.remove_upper_rope(), "coverage: remove remaining ropes")
	_expect(1, "cuffs under wrist rope")

func run() -> void:
	actor = PlayerScene.instantiate()
	root.add_child(actor)
	body = actor.body
	_layers()
	_shared_belt()
	_single_sites()
	_rope()
	actor.free()
	print("RESTRAINT COUNT ", checks, " checks ", errors, " errors")
	quit(int(errors > 0))
