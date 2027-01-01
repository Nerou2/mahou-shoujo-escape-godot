extends RefCounted

# 接7（Sevens）牌局内核 —— 与 UI 分离，方便验证
# 洗牌照抄原包 card_round41.gd 的 Fisher–Yates，但改用固定种子（同种子 → 同一副牌）
# 接7 规则：某花色的 7 先出；之后该花色可按大小上下接；接不上就过；先出完者胜，其余按剩牌记分

const SUITS := ["♠", "♥", "♦", "♣"]
const RANKS := ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]

var seed_value := 0
var deck := []            # 52 张，id 0..51
var hands := {}           # 玩家名 -> Array[int]
var table_low := {}       # 花色 -> 该花色已接出的最小 rank
var table_high := {}      # 花色 -> 最大 rank
var order := []           # 玩家名（轮转顺序）
var turn := 0             # order 里的下标
var log_lines := []       # 出牌记录（各机录入后应完全一致）
var finished := false
var starter := ""

static func card_name(cid: int) -> String:
	var s := int(cid) / 13
	var r := int(cid) % 13
	return SUITS[s] + RANKS[r]

static func suit_of(cid: int) -> int:
	return int(cid) / 13

static func rank_of(cid: int) -> int:
	return int(cid) % 13

# 确定性洗牌：同 seed → 同 deck（跨机器一致）
func shuffle(players: Array, s: int) -> void:
	seed_value = s
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	deck = []
	for i in range(52):
		deck.append(i)
	for k in range(deck.size() - 1, 0, -1):
		var pick: int = rng.randi_range(0, k)
		var swap = deck[k]
		deck[k] = deck[pick]
		deck[pick] = swap
	order = []
	for p in players:
		order.append(str(p))
	hands = {}
	for p in order:
		hands[p] = []
	# 轮流发牌（照原包 pop_back 的节奏）
	var i := 0
	while deck.size() > 0:
		var who: String = order[i % order.size()]
		hands[who].append(deck.pop_back())
		i += 1
	for p in order:
		hands[p].sort()
	table_low = {}
	table_high = {}
	for su in range(4):
		table_low[su] = -1
		table_high[su] = -1
	turn = 0
	log_lines = []
	finished = false
	starter = order[0]

# 牌堆指纹：各机比对用（纯自算，跨机器稳定）
func fingerprint() -> String:
	var h := 0
	var all := []
	for p in order:
		for c in hands[p]:
			all.append(int(c))
	for c2 in all:
		h = (h * 31 + c2) % 1000000007
	return "%08d" % h

func cur_player() -> String:
	if order.size() == 0:
		return ""
	return order[turn % order.size()]

func next_player() -> void:
	turn = (turn + 1) % order.size()

func has_card(who: String, cid: int) -> bool:
	var h = hands.get(who)
	if not (h is Array):
		return false
	return h.has(cid)

func legal(who: String, cid: int) -> bool:
	if finished:
		return false
	if not has_card(who, cid):
		return false
	var su := suit_of(cid)
	var rk := rank_of(cid)
	if table_high[su] < 0:
		return rk == 6            # 只有该花色的 7 能开局
	if rk == table_low[su] - 1:
		return true
	if rk == table_high[su] + 1:
		return true
	return false

# 出牌：返回 "" 表示成功，否则返回原因
func play(who: String, cid: int) -> String:
	if who != cur_player():
		return "还没轮到你（当前：%s）" % cur_player()
	if not legal(who, cid):
		if not has_card(who, cid):
			return "%s 手里没有 %s" % [who, card_name(cid)]
		return "%s 现在不能出（该花色还没连到这张）" % card_name(cid)
	var h = hands[who]
	h.erase(cid)
	var su := suit_of(cid)
	var rk := rank_of(cid)
	if table_high[su] < 0:
		table_low[su] = rk
		table_high[su] = rk
	else:
		if rk < table_low[su]:
			table_low[su] = rk
		if rk > table_high[su]:
			table_high[su] = rk
	log_lines.append("%s 出 %s" % [who, card_name(cid)])
	if h.size() == 0:
		finished = true
		return ""
	next_player()
	return ""

func pass_turn(who: String) -> String:
	if who != cur_player():
		return "还没轮到你（当前：%s）" % cur_player()
	log_lines.append("%s 过" % who)
	next_player()
	return ""

func any_legal(who: String) -> bool:
	var h = hands.get(who)
	if not (h is Array):
		return false
	for c in h:
		if legal(who, int(c)):
			return true
	return false

# 结算：先出完者 0 分；其余按剩牌数记分
func settle() -> Dictionary:
	var out := {}
	for p in order:
		var h = hands[p]
		var n: int = h.size() if h is Array else 0
		out[p] = n
	return out

func table_text() -> String:
	var parts := []
	for su in range(4):
		if table_high[su] < 0:
			parts.append("%s 未开" % SUITS[su])
		else:
			parts.append("%s %s~%s" % [SUITS[su], RANKS[table_low[su]], RANKS[table_high[su]]])
	return "　".join(parts)
