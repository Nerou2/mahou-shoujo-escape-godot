extends RefCounted

# 吹牛（Cheat / 讲大话）牌局内核 —— 与 UI 分离，方便验证
# 洗牌照抄 sevens.gd：RandomNumberGenerator + rng.seed = 种子 + Fisher–Yates（同种子 → 同一副牌）
# 规则（v1.2.1 用户确认版，勿自行发挥）：
#  - 整副 52 张发完：2 人各 26；3 人 18/17/17；4 人 13
#  - 轮到你：扣着出 1–4 张 + 声明一个点数（A–K）；只记张数与声明，不揭示真实牌
#  - 下家可以点「抓」：翻开刚出的那几张 → 有与声明不符的 → 声明为假 → 出牌者吃掉整堆；
#    全部相符 → 质疑者吃掉整堆
#  - 吃完整堆后：由**本次质疑里没吃整堆的那一方**开新堆并先出牌（v1.2.1 改）
#      声明为假（出牌者吃） → 质疑者开新堆
#      声明为真（质疑者吃） → 出牌者开新堆
#  - 最后一手可以抓（v1.2.1 新增）：出完最后几张后**不立刻结束**，轮到下家时给二选一：
#      「不抓（结束本局）」 → 出完者胜，本局结束
#      「抓」且声明为真   → 出完者胜，本局结束
#      「抓」且声明为假   → 出牌者吃整堆（又有牌了）→ 继续打，质疑者开新堆
#  - 整堆（pile）是累积的：下家接着往这堆上加牌；先出完手牌者胜，其余按剩牌数 = 分数

const SUITS := ["♠", "♥", "♦", "♣"]
const RANKS := ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
const MAX_PLAY := 4

var seed_value := 0
var deck := []            # 52 张，id 0..51
var hands := {}           # 玩家名 -> Array[int]
var order := []           # 玩家名（轮转顺序）
var turn := 0             # order 里的下标
var log_lines := []       # 出牌记录（各机录入后应完全一致）
var finished := false
var starter := ""
var winner := ""
var pile := []            # 累积的整堆
var last_cards := []      # 刚出的那几张（「抓」的时候只翻这些）
var pile_claim := -1      # 上一手声明的点数 rank 0..12；-1 = 空堆
var pile_owner := ""      # 上一手出牌的人
var pending_win := false  # 上一手把手里出完了 → 等轮到的下家做「抓 / 不抓」的二选一
var last_discarder := ""  # 上一手出牌的人（pending_win 时 = 待定的胜者）

static func rank_name(r: int) -> String:
	if r < 0 or r >= RANKS.size():
		return "?"
	return RANKS[r]

static func card_name(cid: int) -> String:
	return SUITS[int(cid) / 13] + RANKS[int(cid) % 13]

static func suit_of(cid: int) -> int:
	return int(cid) / 13

static func rank_of(cid: int) -> int:
	return int(cid) % 13

# 确定性洗牌：同 seed → 同 deck（跨机器一致）；整副发完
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
	# 轮流发牌（照原包 pop_back 的节奏）：整副发完
	var i := 0
	while deck.size() > 0:
		var who: String = order[i % order.size()]
		hands[who].append(deck.pop_back())
		i += 1
	for p in order:
		hands[p].sort()
	pile = []
	last_cards = []
	pile_claim = -1
	pile_owner = ""
	pending_win = false
	last_discarder = ""
	turn = 0
	log_lines = []
	finished = false
	winner = ""
	starter = order[0]

# 牌堆指纹：各机比对用（纯自算，跨机器稳定）；含整堆
func fingerprint() -> String:
	var h := 0
	for p in order:
		for c in hands[p]:
			h = (h * 31 + int(c)) % 1000000007
	for c2 in pile:
		h = (h * 31 + int(c2)) % 1000000007
	return "%08d" % h

func cur_player() -> String:
	if order.size() == 0:
		return ""
	return order[turn % order.size()]

func next_player() -> void:
	turn = (turn + 1) % order.size()

func hand_of(who: String) -> Array:
	var h = hands.get(who)
	if h is Array:
		return h
	return []

func has_card(who: String, cid: int) -> bool:
	return hand_of(who).has(cid)

func hand_count(who: String) -> int:
	return hand_of(who).size()

func pile_claim_name() -> String:
	return rank_name(pile_claim)

# 出牌：扣着出 1–4 张 + 声明一个点数（0..12）。返回 "" = 成功，否则返回原因
func discard(who: String, cards: Array, claim: int) -> String:
	if finished:
		return "本局已结束"
	if who != cur_player():
		return "还没轮到你（当前：%s）" % cur_player()
	if pending_win:
		return "上一手把牌出完了 —— 先点「抓」或「不抓（结束本局）」"
	if cards.size() < 1:
		return "至少要扣着出 1 张"
	if cards.size() > MAX_PLAY:
		return "一次最多扣着出 %d 张" % MAX_PLAY
	if claim < 0 or claim > 12:
		return "声明点数要在 A–K 之间"
	var h = hand_of(who)
	for c in cards:
		if not h.has(int(c)):
			return "%s 手里没有 %s" % [who, card_name(int(c))]
	var seen := {}
	for c2 in cards:
		var cid := int(c2)
		if seen.has(cid):
			return "同一张牌不能出两次"
		seen[cid] = true
	for c3 in cards:
		h.erase(int(c3))
		pile.append(int(c3))
	last_cards = []
	for c4 in cards:
		last_cards.append(int(c4))
	pile_claim = claim
	pile_owner = who
	last_discarder = who
	pending_win = false
	log_lines.append("%s 扣着出 %d 张，声明 %s" % [who, cards.size(), rank_name(claim)])
	if h.size() == 0:
		# v1.2.1：不在这里直接判胜 —— 轮到下家时给他「抓 / 不抓（结束本局）」的二选一
		pending_win = true
		next_player()
		return ""
	next_player()
	return ""

# ---- v1.2.1：最后一手的二选一 ----

func win_pending() -> bool:
	return pending_win and not finished

func pending_winner() -> String:
	if not pending_win:
		return ""
	return last_discarder

# 本局判胜（「不抓」或「抓了但声明为真」都走这里）
func _declare_win(w: String) -> void:
	finished = true
	winner = w
	pending_win = false

# 下家点「不抓（结束本局）」：出完牌者胜
func accept_win(who: String) -> Dictionary:
	if finished:
		return {"ok": false, "msg": "本局已结束"}
	if who != cur_player():
		return {"ok": false, "msg": "还没轮到你（当前：%s）" % cur_player()}
	if not pending_win:
		return {"ok": false, "msg": "现在不是「最后一手」的二选一"}
	var w := last_discarder
	var msg := "%s 不抓：%s 出完了手牌 → 本局结束" % [who, w]
	log_lines.append(msg)
	_declare_win(w)
	return {"ok": true, "honest": true, "ended": true, "winner": w, "eater": "", "count": 0, "bad": [], "shown": [], "msg": msg}

# 抓：翻开刚出的那几张。返回 {ok, honest, eater, count, bad, shown, msg}
func challenge(who: String) -> Dictionary:
	if finished:
		return {"ok": false, "msg": "本局已结束"}
	if who != cur_player():
		return {"ok": false, "msg": "还没轮到你（当前：%s）" % cur_player()}
	if last_cards.size() == 0 or pile_owner == "":
		return {"ok": false, "msg": "现在没有刚出的牌可以抓"}
	if pile_owner == who:
		return {"ok": false, "msg": "不能抓自己刚出的牌"}
	var claimed := pile_claim
	var accused := pile_owner
	var bad := []
	var shown := []
	for c in last_cards:
		var cid := int(c)
		shown.append(card_name(cid))
		if rank_of(cid) != claimed:
			bad.append(cid)
	var honest := bad.size() == 0
	var eater := accused
	if honest:
		eater = who
	var eh = hand_of(eater)
	var taken := pile.size()
	for c2 in pile:
		eh.append(int(c2))
	eh.sort()
	pile = []
	last_cards = []
	pile_claim = -1
	pile_owner = ""
	var msg := ""
	if honest:
		msg = "抓错：%s 声明的 %s 全是真的（刚出 %s）→ %s 吃掉整堆 %d 张" % [accused, rank_name(claimed), " ".join(shown), eater, taken]
	else:
		msg = "抓到了：%s 声明的 %s 里有 %d 张不是（刚出 %s）→ %s 吃掉整堆 %d 张" % [accused, rank_name(claimed), bad.size(), " ".join(shown), eater, taken]
	log_lines.append(msg)
	var was_pending := pending_win
	var pending_winner_name := last_discarder
	if was_pending:
		# 最后一手被抓：声明为真 → 出完者胜；声明为假 → 出牌者吃堆后继续打
		pending_win = false
		if honest:
			_declare_win(pending_winner_name)
			return {"ok": true, "honest": true, "ended": true, "winner": pending_winner_name,
				"eater": eater, "count": taken, "bad": bad, "shown": shown,
				"msg": msg + "；%s 的手牌已出完 → 本局结束" % pending_winner_name}
	# v1.2.1：吃完整堆后由**没吃整堆的那一方**开新堆并先出牌
	var opener := accused
	if eater == accused:
		opener = who
	pending_win = false
	for i in range(order.size()):
		if order[i] == opener:
			turn = i
			break
	return {"ok": true, "honest": honest, "ended": false, "winner": "", "eater": eater,
		"opener": opener, "count": taken, "bad": bad, "shown": shown, "msg": msg + "；由 %s 开新堆" % opener}

# 结算：先出完者 0 分；其余按剩牌数记分
func settle() -> Dictionary:
	var out := {}
	for p in order:
		out[p] = hand_count(p)
	return out

func table_text() -> String:
	if pending_win:
		return "最后一手：%s 已把手牌出完（刚出 %d 张、声明 %s）→ 轮到的人选「抓」或「不抓」" % [
			last_discarder, last_cards.size(), rank_name(pile_claim)]
	if pile.size() == 0:
		return "牌堆空，随便声明一个点数开新堆"
	var who := pile_owner
	if who == "":
		who = "?"
	return "整堆 %d 张；%s 声明 %s（刚出 %d）" % [pile.size(), who, rank_name(pile_claim), last_cards.size()]
