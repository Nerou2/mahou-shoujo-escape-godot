extends RefCounted

# Native tier-four takes. Each entry is [key, in, out, gain dB].
# Cut only in the rests between breaths, leaving the attack and exhale intact.
const Open := [
	["qte/high/01", .96, 2.17, 2.0],
	["qte/high/01", 2.74, 3.39, 0.0],
	["qte/high/02", .05, 1.16, -2.0],
	["qte/high/02", 1.24, 2.18, 1.0],
	["qte/high/02", 2.40, 3.87, 1.0],
	["qte/high/03", .05, .81, -2.0],
	["qte/high/03", 1.08, 1.76, -3.0],
	["qte/high/03", 2.35, 3.40, 0.0],
]
const Muffled := [
	["reaction/gag_tense/01", .05, .53, -3.0],
	["reaction/gag_tense/01", 1.60, 2.16, -3.0],
	["reaction/gag_tense/02", .05, .57, -6.0],
	["reaction/gag_tense/02", 1.78, 2.17, 0.0],
	["reaction/gag_tense/03", .05, .47, -6.0],
	["reaction/gag_tense/04", 1.74, 2.23, -2.0],
	["reaction/gag_tense/05", 1.36, 2.01, -4.0],
	["reaction/gag_tense/06", 1.47, 1.92, -5.0],
	["reaction/gag_effort/01", .05, .87, -3.0],
	["reaction/gag_effort/02", .05, .81, -3.0],
	["reaction/gag_effort/03", 1.13, 1.93, -1.0],
	["reaction/gag_effort/08", .05, .89, -2.0],
]

var _bags := [[], []]
var _last := ""
var rng := RandomNumberGenerator.new()

func pick(muffled: bool, seconds: float) -> Array:
	var bag: Array = _bags[int(muffled)]
	if bag.is_empty(): bag.assign(Muffled if muffled else Open)
	# Prefer a complete phrase near the end, and a different recording on each draw.
	var best := 0
	var score := -INF
	for i in bag.size():
		var clip: Array = bag[i]
		var left: float = seconds - (clip[2] - clip[1]) - .05
		var weight := rng.randf() - (4.0 if clip[0] == _last else 0.0)
		if left < 0.0: weight += 4.0 * left
		elif left < .42: weight -= 3.5 * left
		if weight > score:
			best = i
			score = weight
	var next: Array = bag.pop_at(best)
	_last = next[0]
	return next
