extends RefCounted

const Binding := preload("res://player/restraint.gd")
const Kind := Binding.Kind
const BASE := [1.0,0.5,1.0,2.0,3.0,4.0]
const FIT := [1.5,1.0,0.5,0.25]

var rows := []
var subtotal := 0.0
var multiplier := 1.0
var hardcore := false
var gross := 0.0
var coins := 0
var _quote := ~0

func expected_coins() -> int:
	return ~_quote

static func factor(alert: int) -> float:
	if alert >= 100: return 2.0
	if alert >= 90: return 1.75
	if alert >= 70: return 1.5
	if alert >= 40: return 1.3
	return 1.15 if alert >= 20 else 1.0

static func payout(value: float) -> int:
	var reduced := minf(value,10.0) + clampf(value-10.0,0.0,20.0)*0.5 + maxf(0.0,value-30.0)*0.25
	return floori(reduced + 0.0000001)

static func weight(item: Binding) -> float:
	if item.motor: return 0.5
	if item.is_sleeve: return 2.0
	if item.kind in [Kind.JACKET,Kind.UPPER_ROPE]: return 2.5
	if item.kind in [Kind.LATEX_SUIT,Kind.LATEX_SUIT_II]: return 4.0
	if item.kind in Binding.SHACKLES or item.kind == Kind.TOE_CUFFS: return 1.25
	return 1.0

func _init(actor, alert: int, hard: bool, names: Dictionary = {}) -> void:
	hardcore = hard
	multiplier = factor(alert)
	# The garter is the only active piece during transformation and never scores.
	if actor.body.miracle_rank: return
	var groups := {}
	for point in actor.body._worn:
		var item: Binding = actor.body.binding_at(point)
		if item.kind in [Kind.GARTER,Kind.SHOULDER_STRAP]: continue
		var key: RefCounted = item.upper_rope if item.upper_rope else item
		if not groups.has(key): groups[key] = []
		groups[key].append(point)
	for points in groups.values():
		var item: Binding = actor.body.binding_at(points[0])
		if not item.upper_rope and points.any(func(slot): return actor.escape.can_untie(slot)): continue
		var state := -1
		for point in points:
			if item.upper_rope and actor.escape.can_untie(point): continue
			var piece: Binding = actor.body.binding_at(point)
			state = maxi(state,piece.state())
			if piece.has_slip_track: state = maxi(state,piece.state(Binding.Method.SLIP))
		if state < 0: continue
		var lock := 1.5 if item.lock_kind == &"special_restraint" else (1.25 if item.has_lock else 1.0)
		var base: float = BASE[clampi(item.level,0,BASE.size()-1)]
		var scale := weight(item)
		var amount: float = base * FIT[state] * lock * scale
		var title := item.display_name
		var site: String = names.get(points[0],"")
		if not site.is_empty() and points.size()==1 and not title.contains(site): title = site + " · " + title
		rows.append({"title":title,"level":item.level,"base":base,"state":state,"lock":lock,"scale":scale,"amount":amount})
		subtotal += amount
	gross = subtotal * multiplier * (1.5 if hard else 1.0)
	coins = payout(gross)
	_quote = ~coins
