extends RefCounted

# Authoritative table. Only view_for() leaves the host. No deck, secret key
# or other player's hand is present in a normal turn packet.
const Land = preload("res://multiplayer/cards/landlord.gd")
const LAND = 1
const COLORS = 2
const POINTS = 3
const NAMES = ["", "斗地主", "彩牌接龙", "21 点"]
const PIPS = ["3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K", "A", "2", "小王", "大王"]
const INKS = ["朱红", "湖蓝", "松绿", "金黄"]
const FACES = ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "跳过", "反向", "+2"]
const LIMIT = 35000
const SHORT = 16000

var mode = 0
var phase = ""
var seats = []
var deck = []
var hands = {}
var turn = 0
var serial = 0
var deadline = 0
var actions = 0
var status = ""
var deltas = {}
var summary = ""
var agreed = []
var multiplier = 1
var boss = 0
var base = []
var table = []
var combo = []
var leader = 0
var passes = 0
var bids = 0
var direction = 1
var ink = -1
var pile = []
var held = []
var rng = RandomNumberGenerator.new()


static func capacity(kind):
	return 3 if kind == LAND else 6


static func minimum(kind):
	return 3 if kind == LAND else 2


static func size_of(kind):
	return [0, 54, 56, 52][kind]


static func shade(c):
	return int(c / 13) if c < 52 else -1


static func label(kind, c):
	if kind == COLORS:
		return INKS[shade(c)] + " " + FACES[c % 13] if c < 52 else "换色 " + str(c - 51)
	if c >= 52:
		return PIPS[Land.rank_of(c)]
	return ["黑桃", "红心", "梅花", "方块"][c % 4] + " " + PIPS[Land.rank_of(c)]


static func points(list):
	var total = 0
	var aces = 0
	for c in list:
		var r = Land.rank_of(c)
		if r == 11:
			aces += 1
			total += 11
		elif r == 12:
			total += 2
		else:
			total += mini(10, r + 3)
	while total > 21 and aces > 0:
		total -= 10
		aces -= 1
	return total


static func fits(card, top, active):
	return card >= 52 or shade(card) == active or (top < 52 and card % 13 == top % 13)


static func legal_hand(chosen, hand):
	if not chosen is Array or chosen.is_empty() or chosen.size() > hand.size():
		return false
	var used = {}
	for c in chosen:
		if not c is int or c not in hand or used.has(c):
			return false
		used[c] = true
	return true


func _shuffle(list):
	for k in range(list.size() - 1, 0, -1):
		var pick = rng.randi_range(0, k)
		var swap = list[k]
		list[k] = list[pick]
		list[pick] = swap


func _next(id, offset = 1):
	return seats[posmod(seats.find(id) + offset * direction, seats.size())]


func deal(kind, ids, now):
	if phase or kind not in [LAND, COLORS, POINTS] or ids.size() < minimum(kind) or ids.size() > capacity(kind):
		return false
	for id in ids:
		if not id is int or id < 1 or id > 16 or id in seats:
			return false
		seats.append(id)
		hands[id] = []
	mode = kind
	rng.randomize()
	deck = range(size_of(mode))
	_shuffle(deck)
	turn = seats[rng.randi_range(0, seats.size() - 1)]
	for n in [0, 17, 5, 2][mode]:
		for id in seats:
			hands[id].append(deck.pop_back())
	if mode != POINTS:
		for id in seats:
			hands[id].sort()
	if mode == LAND:
		phase = "bid"
		base = deck.duplicate()
		deck.clear()
		status = "先叫先得 · 无人叫时由首家当地主"
	elif mode == COLORS:
		phase = "play"
		for i in deck.size():
			if deck[i] < 52 and deck[i] % 13 < 10:
				var start = deck.pop_at(i)
				pile = [start]
				ink = shade(start)
				table = [start]
				break
		status = "跟同色或同点数，先出完获胜"
	else:
		phase = "play"
		for id in seats:
			if points(hands[id]) == 21:
				held.append(id)
		if turn in held:
			_advance_points()
		if phase != "result":
			status = "A 算 1 或 11 · 不超过 21 点"
	_stamp(now)
	return true


func _stamp(now):
	serial += 1
	deadline = now + (SHORT if phase in ["bid", "double"] else LIMIT)


func _finish(winners, losers, reason):
	if phase == "result":
		return
	phase = "result"
	turn = 0
	summary = reason
	for id in seats:
		deltas[id] = (40 if id in winners else (-20 if id in losers else 0)) * multiplier


func _single_win(id, reason):
	_finish([id], seats.filter(func(other): return other != id), reason)


func _land_end(won):
	var farmers = seats.filter(func(id): return id != boss)
	_finish([boss] if won else farmers, farmers if won else [boss], "地主获胜" if won else "农民获胜")


func _bid(yes):
	bids += 1
	if not yes and bids < seats.size():
		turn = _next(turn)
		status = "上家不叫 · 轮到下一家"
		return
	boss = turn if yes else _next(turn)
	hands[boss].append_array(base)
	hands[boss].sort()
	phase = "double"
	turn = 0
	status = "任一人选择加倍，全桌翻倍一次"


func _play_land(id, cards):
	if not legal_hand(cards, hands[id]):
		return "请选择自己手中的牌"
	var kind = Land.classify(cards)
	if not kind:
		return "牌型不成立，试试提示"
	if not Land.beats(kind, combo):
		return "请出更大的同类牌，或使用炸弹"
	for c in cards:
		hands[id].erase(c)
	table = cards.duplicate()
	table.sort()
	combo = kind
	leader = id
	passes = 0
	status = kind[0]
	if not hands[id]:
		_land_end(id == boss)
	else:
		turn = _next(id)
	return ""


func _skip():
	if not combo:
		return "新一轮需要先出牌"
	passes += 1
	turn = _next(turn)
	if turn == leader:
		table.clear()
		combo = []
		leader = 0
		status = "两家不出 · 新一轮自由出牌"
	else:
		status = "上家不出 · " + str(combo[0])
	return ""


func _draw(id, qty):
	var taken = 0
	for i in qty:
		if deck.is_empty():
			if pile.size() <= 1:
				break
			var top = pile.pop_back()
			deck = pile
			pile = [top]
			_shuffle(deck)
		hands[id].append(deck.pop_back())
		taken += 1
	hands[id].sort()
	return taken


func _color_end():
	var best = 100
	for hand in hands.values():
		best = mini(best, hand.size())
	var first = seats.filter(func(id): return hands[id].size() == best)
	_finish(
		first if first.size() == 1 else [],
		seats.filter(func(id): return id not in first),
		"手牌最少获胜" if first.size() == 1 else "手牌最少者并列"
	)


func _color(id, op, arg):
	if op == "draw":
		for card in hands[id]:
			if fits(card, table[0], ink):
				return "手里有能接的牌"
		var count = _draw(id, 1)
		status = "上家摸了 1 张" if count else "牌堆已空，跳过一轮"
		passes = passes + 1 if count == 0 else 0
		if passes >= seats.size():
			_color_end()
		else:
			turn = _next(id)
		return ""
	if op != "play" or not arg is Array or arg.size() != 2 or not arg[0] is int or not arg[1] is int:
		return "请选择一张牌"
	var card = arg[0]
	if card not in hands[id] or not fits(card, table[0], ink):
		return "请跟同色、同点数或出换色牌"
	if card >= 52 and arg[1] not in range(4):
		return "请先选择下一种颜色"
	hands[id].erase(card)
	passes = 0
	ink = arg[1] if card >= 52 else shade(card)
	pile.append(card)
	table = [card]
	leader = id
	status = "接 " + INKS[ink]
	var step = 1
	if card < 52:
		match card % 13:
			10:
				step = 2
				status = "跳过下一家"
			11:
				direction = -direction
				if seats.size() == 2:
					step = 2
				status = "方向反转" if step == 1 else "反向 · 再出一次"
			12:
				var n = _draw(_next(id), 2)
				status = "下家摸 %d 张并跳过" % n
				step = 2
	if not hands[id]:
		_single_win(id, "率先出完手牌")
	else:
		turn = _next(id, step)
	return ""


func _advance_points():
	if held.size() == seats.size():
		var best = 0
		for hand in hands.values():
			var pt = points(hand)
			if pt <= 21:
				best = maxi(best, pt)
		if not best:
			_finish([], [], "全员爆点 · 和局")
			return
		var top = seats.filter(func(j): return points(hands[j]) == best)
		_finish(
			top if top.size() == 1 else [],
			seats.filter(func(j): return j not in top),
			"%d 点获胜" % best if top.size() == 1 else "%d 点并列 · 同分者和局" % best
		)
		return
	while turn in held:
		turn = _next(turn)


func _black(id, op):
	if op == "take":
		if deck.is_empty():
			return "牌堆已空，请停牌"
		hands[id].append(deck.pop_back())
		status = "上家要牌"
		var value = points(hands[id])
		if value < 21:
			return ""
		status = "凑到 21 点" if value == 21 else "超过 21 点"
	elif op == "hold":
		status = "已停牌"
	else:
		return "请选择要牌或停牌"
	held.append(id)
	_advance_points()
	return ""


# All player-originated actions are validated on the host, including a
# turn serial so a double tap cannot spend the next turn after a skip.
func move(id, step, op, arg, now):
	if not phase or phase == "result" or id not in seats:
		return "本局已经结束"
	if not step is int or step != serial:
		return "桌面已更新，请按当前牌面操作"
	if phase == "double":
		if op not in ["double", "normal"] or id in agreed:
			return "已选择过倍率"
		agreed.append(id)
		if op == "double":
			multiplier = 2
		if multiplier == 2 or agreed.size() == 3:
			phase = "play"
			turn = boss
			status = "地主先出 · 本局 ×%d" % multiplier
			_stamp(now)
		# Simultaneous choices deliberately share a serial.
		return ""
	if id != turn:
		return "还没轮到你"
	var error = ""
	if phase == "bid":
		if op not in ["bid", "yield"]:
			return "请选择叫地主或不叫"
		_bid(op == "bid")
	elif mode == LAND:
		if op == "pass":
			error = _skip()
		elif op == "play":
			error = _play_land(id, arg)
		else:
			return "请选择出牌或不出"
	elif mode == COLORS:
		error = _color(id, op, arg)
	else:
		error = _black(id, op)
	if error:
		return error
	actions += 1
	if mode == COLORS and phase != "result" and actions >= 240:
		_color_end()
	_stamp(now)
	return ""


func timeout(now):
	if phase == "result" or now < deadline:
		return false
	if phase == "double":
		phase = "play"
		turn = boss
		status = "按原分开始 · 地主先出"
		_stamp(now)
	elif phase == "bid":
		move(turn, serial, "yield", 0, now)
	elif mode == LAND:
		if combo:
			move(turn, serial, "pass", 0, now)
		else:
			move(turn, serial, "play", Land.suggest(hands[turn], []), now)
	elif mode == COLORS:
		for c in hands[turn]:
			if fits(c, table[0], ink):
				move(turn, serial, "play", [c, 0], now)
				return true
		move(turn, serial, "draw", 0, now)
	else:
		move(turn, serial, "hold", 0, now)
	return true


func forfeit(id, now):
	if phase == "result" or id not in seats:
		return
	if mode == LAND and boss:
		_land_end(id != boss)
	elif seats.size() == 2:
		_single_win(_next(id), "对方认输")
	else:
		_finish([], [id], "有人认输 · 其余玩家和局")
	_stamp(now)


func view_for(id, now):
	var v = {
		"mode": mode,
		"phase": phase,
		"step": serial,
		"seats": seats.duplicate(),
		"turn": turn,
		"status": status,
		"mult": multiplier,
		"boss": boss,
		"leader": leader,
		"left": maxi(0, deadline - now),
		"counts": {},
		"table": table.duplicate(),
		"hand": hands[id].duplicate(),
		"held": held.duplicate(),
		"ink": ink,
		"order": direction,
		"base": base.duplicate() if boss else [],
		"answered": id in agreed,
		"combo": combo.duplicate(),
		"remaining": deck.size()
	}
	for other in seats:
		v.counts[other] = hands[other].size()
	if mode == POINTS:
		v.up = {}
		for other in seats:
			v.up[other] = hands[other][0]
	if phase == "result":
		v.delta = deltas.duplicate()
		v.summary = summary
		v.totals = {}
		if mode == POINTS:
			for other in seats:
				v.totals[other] = points(hands[other])
	return v
