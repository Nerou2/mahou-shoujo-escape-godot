extends RefCounted


# One card ID per physical card. Ranks follow 3 ... A, 2, small and big joker.
static func rank_of(c: int) -> int:
	return c / 4 if c < 52 else c - 39


static func groups(cards):
	var g = {}
	for c in cards:
		var r = rank_of(c)
		if not g.has(r):
			g[r] = []
		g[r].append(c)
	return g


static func shape(kind, rank, n, run = 1):
	return [kind, rank, n, run]


static func classify(cards):
	var n = cards.size()
	if n < 1 or n > 20:
		return []
	var g = groups(cards)
	var keys = g.keys()
	keys.sort()
	var low = keys[0]
	var high = keys[-1]
	if keys.size() == 1:
		if n > 4:
			return []
		return shape(["", "单张", "对子", "三张", "炸弹"][n], high, n)
	if n == 2 and low == 13 and high == 14:
		return shape("王炸", 14, 2)
	var counts = [[], [], [], [], []]
	for r in keys:
		if g[r].size() > 4:
			return []
		counts[g[r].size()].append(r)
	if keys.size() == 2 and counts[3]:
		if n == 4:
			return shape("三带一", counts[3][0], n)
		if n == 5:
			return shape("三带二", counts[3][0], n)
	if counts[4].size() == 1:
		if n == 6:
			return shape("四带二", counts[4][0], n)
		if n == 8 and counts[2].size() == 2:
			return shape("四带两对", counts[4][0], n)
	if high <= 11 and high - low + 1 == keys.size():
		if n >= 5 and n == keys.size():
			return shape("顺子", high, n, n)
		if keys.size() >= 3 and counts[2].size() == keys.size():
			return shape("连对", high, n, keys.size())
		if counts[3].size() == keys.size():
			return shape("飞机", high, n, keys.size())
	# Wings cannot reuse a rank from the triple sequence.
	for width in [4, 5]:
		if n % width != 0 or n / width < 2:
			continue
		var length = n / width
		for base in range(13 - length):
			var ok = true
			for v in range(base, base + length):
				if not g.has(v) or g[v].size() != 3:
					ok = false
					break
			if not ok:
				continue
			if width == 5 and counts[2].size() != length:
				continue
			return shape("飞机带单" if width == 4 else "飞机带对", base + length - 1, n, length)
	return []


static func beats(a, b):
	if not a:
		return false
	if not b:
		return true
	if b[0] == "王炸":
		return false
	if a[0] == "王炸":
		return true
	if a[0] == "炸弹" and b[0] != "炸弹":
		return true
	return a[0] == b[0] and a[2] == b[2] and a[1] > b[1]


static func _with_extras(g, keys, core, num, width):
	if num == 0:
		return core
	var taken = groups(core)
	var tmp = core.duplicate()
	# Prefer natural singletons/pairs over breaking complete sets.
	for size in range(width, 5):
		for r in keys:
			if taken.has(r) or g[r].size() != size:
				continue
			var amount = mini(num, size) if width == 1 else 2
			tmp.append_array(g[r].slice(0, amount))
			num -= amount
			if num == 0:
				return tmp
	return []


static func suggest(hand, previous):
	if hand.is_empty():
		return []
	if beats(classify(hand), previous):
		return hand.duplicate()
	var g = groups(hand)
	var keys = g.keys()
	keys.sort()
	if not previous:
		# A lead can always be made. Prefer a long run to spending a bomb.
		for width in [3, 2, 1]:
			for base in keys:
				var line = []
				for r in range(base, 12):
					if not g.has(r) or g[r].size() != width:
						break
					line.append_array(g[r])
				if line.size() >= ([0, 5, 6, 6][width]):
					return line
		var part = g[keys[0]]
		if part.size() == 3:
			var plus = _with_extras(g, keys, part, 1, 1)
			if plus:
				return plus
		return part.duplicate()
	var kind = previous[0]
	if kind == "王炸":
		return []
	var length = previous[3]
	var copies = (
		{
			"单张": 1,
			"对子": 2,
			"三张": 3,
			"三带一": 3,
			"三带二": 3,
			"顺子": 1,
			"连对": 2,
			"飞机": 3,
			"飞机带单": 3,
			"飞机带对": 3,
			"四带二": 4,
			"四带两对": 4,
			"炸弹": 4
		}
		. get(kind, 0)
	)
	if copies == 0:
		return []
	for base in keys:
		var high = base + length - 1
		if high <= previous[1] or (length > 1 and high > 11):
			continue
		var line = []
		for r in range(base, high + 1):
			if not g.has(r) or g[r].size() < copies:
				break
			line.append_array(g[r].slice(0, copies))
		if line.size() != copies * length:
			continue
		var wing = 2 if kind in ["三带二", "飞机带对", "四带两对"] else 1
		var attempt = _with_extras(g, keys, line, previous[2] - line.size(), wing)
		if beats(classify(attempt), previous):
			return attempt
	if kind != "炸弹":
		for r in keys:
			if g[r].size() == 4:
				return g[r].duplicate()
	if g.has(13) and g.has(14):
		return [52, 53]
	return []
