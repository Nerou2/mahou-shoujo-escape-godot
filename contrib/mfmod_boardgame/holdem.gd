extends RefCounted
# 德扑简化版（Hold'em）牌局内核 —— 与 UI 分离，方便验证
# 洗牌照抄 sevens.gd / cheat.gd：RandomNumberGenerator + rng.seed = 种子 + Fisher–Yates（同种子 → 同一副牌）
# 规则（简化版，勿自行发挥）：
#  - 2–6 人；每人 2 张底牌；公共牌 5 张（翻牌 3 / 转牌 1 / 河牌 1）
#  - 盲注固定（页面给起手筹码 / 小盲 / 大盲）；大盲 = 最小下注额与最小加注幅度
#  - 4 条街：翻牌前 → 翻牌 → 转牌 → 河牌，每街动作 弃牌 / 过牌 / 跟注 / 加注
#  - 一轮结束条件：本街所有未弃牌玩家下注额相等，且自最后一次加注之后人人都有机会再行动
#  - **不做边池、不做全下**：筹码不足跟注时「跟到剩余为止」，该玩家标记 all_in，
#    之后本街不再需要他行动；若某一街所有人都已见底则直接跳到摊牌
#  - 摊牌：仍未被弃牌者 7 选 5 比大小，平局均分底池（余数按座位顺序给靠前的人）
#  - 结算：输赢筹码按「100 筹码 = 1 分」换算（换算率可作参数），输出每人分数增量供 UI 调 _add_player
#
# 编码约定（与 sevens.gd / cheat.gd 完全一致）：牌 id 0..51，suit = id/13，rank = id%13，
# **rank 0=A, 1=2, 2=3, ... 8=9, 9=10, 10=J, 11=Q, 12=K**。
# 注意：这个 rank 顺序不是「牌力顺序」（A 在扑克力上比 K 大），所以内部评估统一用
# `_strength(rank)` 换到牌力序（2=0 … K=11、A=12）再排序/比较，避免 A 被当成最小牌。
# evaluate7 的 tiebreak 也按牌力序给出（越大越强，A=12）。
const SUITS := ["♠", "♥", "♦", "♣"]
const RANKS := ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
# 牌型等级：越大越强
const H_HIGH := 0
const H_PAIR := 1
const H_TWO_PAIR := 2
const H_TRIPS := 3
const H_STRAIGHT := 4
const H_FLUSH := 5
const H_FULL_HOUSE := 6
const H_QUADS := 7
const H_STRAIGHT_FLUSH := 8
const HAND_NAMES := [
	"高牌", "一对", "两对", "三条", "顺子", "同花", "葫芦", "四条", "同花顺"
]
# 街：0 翻牌前 1 翻牌 2 转牌 3 河牌 4 摊牌
const STREET_NAMES := ["翻牌前", "翻牌", "转牌", "河牌", "摊牌"]
const STREET_REVEAL := [0, 3, 1, 1, 0]
const MAX_PLAYERS := 6
const MIN_PLAYERS := 2
const DEFAULT_RATE := 100
const POT_CAP := 100000000     # 底池上限（防止异常数值把状态搞崩）
var seed_value := 0
var deck := []            # 52 张，id 0..51；发牌后剩下的（不含已发出的底牌与公共牌）
var order := []           # 玩家名（座位顺序，index 0 = 按钮位）
var hole := {}            # 玩家名 -> Array[int]（2 张底牌）
var board := []           # 公共牌，逐街揭示，长度 0..5
var board_all := []       # 本局将揭示的全部 5 张公共牌
var chips := {}           # 玩家名 -> 当前剩余筹码
var start_chips := {}     # 玩家名 -> 起手筹码
var all_in := {}          # 玩家名 -> bool（筹码已见底）
var folded := {}          # 玩家名 -> bool
var bet_this := {}        # 玩家名 -> 本街已下注
var total_bet := {}       # 玩家名 -> 本局累计下注
var acted := {}           # 玩家名 -> 本街是否已经行动过（自最后一次加注起）
var round_agenda := []    # 本街已行动过的人（记录用）
var round_target := 0     # 本街当前需要跟到的额度
var last_raiser := ""     # 本街最后一个加注/下注的人
var action_order := []    # 本街还需行动的人（按座位顺序）
var ptr := 0              # 指向 action_order
var actor := ""           # 本次动作的玩家（_finish_action 必须用它，不能用 action_order[ptr]）
var action_count := 0      # 本局动作计数（死循环保护）
var button := 0           # 按钮位在 order 里的下标
var sb := 0               # 小盲
var bb := 0               # 大盲
var pot := 0              # 底池（含盲注）
var street := 0           # 0..3 为四条街，4 = 摊牌
var phase := "betting"    # betting / showdown / done
var payouts := {}         # 玩家名 -> 摊牌分到的筹码
var result := {}          # 玩家名 -> {won, chips_delta, points, hand, tiebreak, hand_name}
var winners := []
var log_lines := []       # 动作记录（各机录入后应完全一致）
var finished := false
static func suit_of(cid: int) -> int:
	return int(cid) / 13
static func rank_of(cid: int) -> int:
	return int(cid) % 13
# 内部 rank（0=A…12=K）→ 牌力序（2=0 … K=11，A=12）
static func _strength(rank: int) -> int:
	return (int(rank) + 12) % 13
# 牌力序 → 内部 rank（evaluate7 的 tiebreak 用牌力序，需要时可用这个换回）
static func _from_strength(strength: int) -> int:
	return (int(strength) + 1) % 13
static func card_name(cid: int) -> String:
	if cid < 0 or cid > 51:
		return "?"
	return SUITS[int(cid) / 13] + RANKS[int(cid) % 13]
static func hand_name(h: int) -> String:
	if h < 0 or h >= HAND_NAMES.size():
		return "?"
	return HAND_NAMES[h]
static func street_name(s: int) -> String:
	if s < 0 or s >= STREET_NAMES.size():
		return "?"
	return STREET_NAMES[s]
# 四舍五入（正负都按「半数进位」）：例如 250/100 = 2.5 → 3 分；-250/100 → -3 分
static func round_half_up(x: float) -> int:
	if x >= 0.0:
		return int(floor(x + 0.5))
	return -int(floor(-x + 0.5))
# ---------- 7 选 5 牌型评估（可单独调用、可断言） ----------
# 5–7 张牌的最佳组合，按「踢脚牌」顺序（牌力序）列出；返回 [等级, 踢脚...]
static func best_key(cards: Array) -> Array:
	var by_rank := {}
	var by_suit := {}
	var i := 0
	while i < cards.size():
		var cid := int(cards[i])
		var su := suit_of(cid)
		var st := _strength(rank_of(cid))
		var lr = by_rank.get(st)
		if lr == null:
			by_rank[st] = []
			lr = by_rank[st]
		(lr as Array).append(cid)
		var ls = by_suit.get(su)
		if ls == null:
			by_suit[su] = []
			ls = by_suit[su]
		(ls as Array).append(cid)
		i += 1
	# 同花 / 同花顺
	var flush_suit := -1
	# 取「最大的那个同花」（同一手牌里最多只有一个 5 张同花）
	var suit_keys = by_suit.keys()
	var fi := 0
	while fi < suit_keys.size():
		var sk := int(suit_keys[fi])
		var sl = by_suit[sk]
		if (sl as Array).size() >= 5:
			flush_suit = sk
		fi += 1
	var flush_strengths := []
	if flush_suit >= 0:
		var fl = by_suit[flush_suit]
		var fj := 0
		while fj < fl.size():
			flush_strengths.append(_strength(rank_of(int(fl[fj]))))
			fj += 1
		flush_strengths.sort()
		flush_strengths.reverse()
	if flush_strengths.size() >= 5:
		var sf := _straight_high(flush_strengths)
		if sf >= 0:
			return [H_STRAIGHT_FLUSH, sf]
	# 四条 / 葫芦 / 三条 / 两对 / 一对（全部在牌力序上统计）
	var quads := -1
	var trips := []
	var pairs := []
	var rank_keys = by_rank.keys()
	var ri := 0
	while ri < rank_keys.size():
		var st2 := int(rank_keys[ri])
		var rl = by_rank[st2]
		var n := (rl as Array).size()
		if n == 4:
			quads = st2
		elif n == 3:
			trips.append(st2)
		elif n == 2:
			pairs.append(st2)
		ri += 1
	trips.sort()
	trips.reverse()
	pairs.sort()
	pairs.reverse()
	if quads >= 0:
		var qk := _highest_excluding(by_rank, [quads])
		return [H_QUADS, quads, int(qk[0])]
	if trips.size() >= 2:
		return [H_FULL_HOUSE, int(trips[0]), int(trips[1])]
	if trips.size() == 1 and pairs.size() >= 1:
		return [H_FULL_HOUSE, int(trips[0]), int(pairs[0])]
	# 顺子（在牌力序上判断；A-2-3-4-5 由 _straight_high 里的 A 当 1 处理）
	var all_strengths := []
	var rj := 0
	while rj < rank_keys.size():
		all_strengths.append(int(rank_keys[rj]))
		rj += 1
	all_strengths.sort()
	all_strengths.reverse()
	var st_line := _straight_high(all_strengths)
	if st_line >= 0:
		return [H_STRAIGHT, st_line]
	if flush_strengths.size() >= 5:
		return [H_FLUSH, int(flush_strengths[0]), int(flush_strengths[1]), int(flush_strengths[2]),
			int(flush_strengths[3]), int(flush_strengths[4])]
	if trips.size() == 1:
		var k1 := _highest_excluding(by_rank, [int(trips[0])])
		return [H_TRIPS, int(trips[0]), int(k1[0]), int(k1[1])]
	if pairs.size() >= 2:
		var k2 := _highest_excluding(by_rank, [int(pairs[0]), int(pairs[1])])
		return [H_TWO_PAIR, int(pairs[0]), int(pairs[1]), int(k2[0])]
	if pairs.size() == 1:
		var k3 := _highest_excluding(by_rank, [int(pairs[0])])
		return [H_PAIR, int(pairs[0]), int(k3[0]), int(k3[1]), int(k3[2])]
	var k4 := _highest_excluding(by_rank, [])
	return [H_HIGH, int(k4[0]), int(k4[1]), int(k4[2]), int(k4[3]), int(k4[4])]
# 顺子高牌：入参是**已降序**的牌力序列表；无顺子返回 -1
# A-2-3-4-5 是最小顺子（高牌 = 5，牌力序 3）；A 只在 A2345 里当 1，其余一律按最大（12）
static func _straight_high(ranks: Array) -> int:
	var uniq := []
	var i := 0
	while i < ranks.size():
		var r := int(ranks[i])
		if not uniq.has(r):
			uniq.append(r)
		i += 1
	if uniq.size() < 5:
		return -1                       # 不够 5 张不同点数，不可能是顺子
	# 普通顺子：以某一档为最高牌，往下连续 5 档都在
	var j := 0
	while j < uniq.size():
		var top_r := int(uniq[j])
		if top_r >= 4:
			var ok := true
			var k := 0
			while k < 5:
				if not uniq.has(top_r - k):
					ok = false
					break
				k += 1
			if ok:
				return top_r
		j += 1
	# 最小顺子 A-2-3-4-5：牌力序 A=12 与 3,2,1,0（5、4、3、2）
	if uniq.has(12) and uniq.has(3) and uniq.has(2) and uniq.has(1) and uniq.has(0):
		return 3                        # 高牌是 5（牌力序 3）
	return -1
# 排除若干「牌力序」之后最高的 3 档（不足补 -1），入参与返回都是牌力序
static func _highest_excluding(by_rank: Dictionary, excl: Array) -> Array:
	var out := []
	var rank_keys = by_rank.keys()
	var i := 0
	while i < rank_keys.size():
		var r := int(rank_keys[i])
		var skip := false
		var e := 0
		while e < excl.size():
			if int(excl[e]) == r:
				skip = true
				break
			e += 1
		if not skip:
			out.append(r)
		i += 1
	out.sort()
	out.reverse()
	while out.size() < 3:
		out.append(-1)
	return out
# 两个「踢脚列表」比大小：a 大返回 1，b 大返回 -1，完全相同返回 0
static func compare_lists(a: Array, b: Array) -> int:
	var n := a.size()
	if b.size() < n:
		n = b.size()
	var i := 0
	while i < n:
		var x := int(a[i])
		var y := int(b[i])
		if x != y:
			return 1 if x > y else -1
		i += 1
	if a.size() == b.size():
		return 0
	return 1 if a.size() > b.size() else -1
# 7 选 5：返回 {rank:int, tiebreak:Array[int]（牌力序，越大越强）, name:String}
static func evaluate7(cards: Array) -> Dictionary:
	var key := best_key(cards)
	var tb := []
	var i := 1
	while i < key.size():
		tb.append(int(key[i]))
		i += 1
	var rank := int(key[0])
	return {"rank": rank, "tiebreak": tb, "name": hand_name(rank)}
# 比大小：a 大返回 1，b 大返回 -1，平返回 0（a/b 为 evaluate7 的结果）
static func compare(a: Dictionary, b: Dictionary) -> int:
	var ra := int(a.get("rank", -1))
	var rb := int(b.get("rank", -1))
	if ra != rb:
		return 1 if ra > rb else -1
	var la = a.get("tiebreak", [])
	var lb = b.get("tiebreak", [])
	return compare_lists(la as Array, lb as Array)
# 把 evaluate7 的踢脚（牌力序）转回内部 rank 编码，便于 UI 显示 A/K/Q…
static func tiebreak_names(ev: Dictionary) -> Array:
	var tb = ev.get("tiebreak", [])
	var out := []
	var i := 0
	while i < (tb as Array).size():
		var rk := _from_strength(int((tb as Array)[i]))
		out.append(RANKS[rk])
		i += 1
	return out
# ---------- 牌堆指纹（纯整数运算，跨机器稳定） ----------
func fingerprint() -> String:
	var h := 0
	for c in deck:
		h = (h * 31 + int(c)) % 1000000007
	for p in order:
		var hc = hole.get(p)
		if hc is Array:
			for c2 in hc:
				h = (h * 31 + int(c2)) % 1000000007
	for c3 in board_all:
		h = (h * 31 + int(c3)) % 1000000007
	return "%08d" % h
# ---------- 开局 ----------
# 校验开局参数：返回 "" = OK，否则原因
static func validate_params(players: Array, chips_v: int, sb_v: int, bb_v: int) -> String:
	if players.size() < MIN_PLAYERS or players.size() > MAX_PLAYERS:
		return "人数要在 %d–%d 人之间（现在 %d）" % [MIN_PLAYERS, MAX_PLAYERS, players.size()]
	var seen := {}
	for p in players:
		var nm := str(p)
		if nm == "":
			return "玩家名不能为空"
		if seen.has(nm):
			return "玩家名重复：%s" % nm
		seen[nm] = true
	if sb_v <= 0 or bb_v <= 0:
		return "盲注要大于 0"
	if sb_v > bb_v:
		return "小盲不能大于大盲"
	if chips_v < bb_v:
		return "起手筹码不能少于大盲（%d）" % bb_v
	return ""
# 发牌：每人 2 张底牌 + 公共牌 5 张；返回 "" = OK
func start(players: Array, s: int, chips_v: int = 1000, sb_v: int = 10, bb_v: int = 20) -> String:
	var err := validate_params(players, chips_v, sb_v, bb_v)
	if err != "":
		return err
	seed_value = s
	sb = sb_v
	bb = bb_v
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	var d := []
	for i in range(52):
		d.append(i)
	for k in range(d.size() - 1, 0, -1):
		var pick: int = rng.randi_range(0, k)
		var swap = d[k]
		d[k] = d[pick]
		d[pick] = swap
	order = []
	for p in players:
		order.append(str(p))
	hole = {}
	chips = {}
	start_chips = {}
	for p2 in order:
		hole[p2] = []
		chips[p2] = chips_v
		start_chips[p2] = chips_v
	# 轮流发底牌（照 sevens/cheat 的节奏：每人一张，转一圈再每人一张）
	var round_i := 0
	while round_i < 2:
		var pi := 0
		while pi < order.size():
			var who := str(order[pi])
			var hh = hole[who]
			(hh as Array).append(int(d.pop_back()))
			pi += 1
		round_i += 1
	for p3 in order:
		var hh2 = hole[p3]
		(hh2 as Array).sort()
	board = []
	board_all = []
	var bi := 0
	while bi < 5:
		board_all.append(int(d.pop_back()))
		bi += 1
	deck = d
	button = 0
	pot = 0
	_all_in_reset()
	street = 0
	phase = "betting"
	payouts = {}
	result = {}
	winners = []
	log_lines = []
	finished = false
	action_count = 0
	# 顺序很重要：先建本街的（清零）状态，再下盲注，否则盲注会被清零
	_begin_round()
	_begin_blinds()
	var b0 := 0
	while b0 < order.size():
		acted[str(order[b0])] = false
		b0 += 1
	# 翻牌前：从大盲的下一位开始（单挑时按钮/小盲先行动，大盲最后）
	action_order = _build_round_order()
	if order.size() == 2:
		ptr = 0
	else:
		ptr = 2
	log_lines.append("开局：种子 %d，%d 人，起手 %d，盲注 %d/%d，按钮 %s" % [
		s, order.size(), chips_v, sb_v, bb_v, str(order[button])])
	return ""
func _all_in_reset() -> void:
	all_in = {}
	folded = {}
	bet_this = {}
	total_bet = {}
	acted = {}
	var i := 0
	while i < order.size():
		var p := str(order[i])
		all_in[p] = false
		folded[p] = false
		bet_this[p] = 0
		total_bet[p] = 0
		acted[p] = false
		i += 1
func _begin_blinds() -> void:
	var n := order.size()
	var sb_who := ""
	var bb_who := ""
	if n == 2:
		sb_who = str(order[button])
		bb_who = str(order[(button + 1) % n])
	else:
		sb_who = str(order[(button + 1) % n])
		bb_who = str(order[(button + 2) % n])
	_post_bet(sb_who, sb)
	_post_bet(bb_who, bb)
	log_lines.append("%s 下小盲 %d，%s 下大盲 %d" % [sb_who, sb, bb_who, bb])
	# 重要：盲注只是「先把钱放进去」，**不算已经行动过** —— 否则大盲/小盲会被误判成
	# 「跟平了不用再动」，导致本街提前结束。这里把所有人复位为「还没行动」。
	var bi2 := 0
	while bi2 < order.size():
		acted[str(order[bi2])] = false
		bi2 += 1
func _post_bet(who: String, amount: int) -> void:
	var pay := amount
	if pay > int(chips.get(who, 0)):
		pay = int(chips.get(who, 0))
		all_in[who] = true
		chips[who] = 0
	else:
		chips[who] = int(chips[who]) - pay
	bet_this[who] = int(bet_this.get(who, 0)) + pay
	total_bet[who] = int(total_bet.get(who, 0)) + pay
	pot += pay
	_sync_round_target()
# 本街行动顺序：按座位，从按钮位的下一位开始（单挑时按钮/小盲先，大盲后）
func _build_round_order() -> Array:
	var n := order.size()
	var out := []
	if n == 0:
		return out
	if n == 2:
		out.append(str(order[button]))
		out.append(str(order[(button + 1) % n]))
		return out
	var i := 0
	while i < n:
		out.append(str(order[(button + 1 + i) % n]))
		i += 1
	return out
# 开一条新街的下注轮：清空本街下注/行动状态
func _begin_round() -> void:
	var i := 0
	while i < order.size():
		var p := str(order[i])
		bet_this[p] = 0
		acted[p] = false
		i += 1
	round_target = 0
	last_raiser = ""
	round_agenda = []
	action_order = []
	ptr = 0
	_reset_round_agenda()
# 按「座位顺序」重建待行动队列（只在新街开始 / 加注重建时调用）
func _reset_round_agenda() -> void:
	_check_agenda_guard()
	var out := []
	var src := _build_round_order()
	var i := 0
	while i < src.size():
		var p := str(src[i])
		if not bool(folded.get(p, false)) and not bool(acted.get(p, false)):
			out.append(p)
		i += 1
	action_order = out
	ptr = 0

# 一个人行动完后：把他从队列里去掉 —— 不重建！这样加注重排的顺序才能保持
# 「从加注者的下一位开始」，不会再被座位顺序冲掉。
func _sync_round_order() -> void:
	var out := []
	var i := 0
	while i < action_order.size():
		var p := str(action_order[i])
		if p != actor and not bool(folded.get(p, false)) and not bool(acted.get(p, false)):
			out.append(p)
		i += 1
	action_order = out
	ptr = 0

# 死循环保护：本局动作次数上限
func _check_agenda_guard() -> void:
	action_count += 1
	if action_count > 20000:
		finished = true
		phase = "done"
		log_lines.append("内部保护：动作次数超过上限，强制结束")
# 有人加注：除加注者外，所有未弃牌者都要再行动一次
func _rebuild_agenda(except_who: String) -> void:
	var i := 0
	while i < order.size():
		var p := str(order[i])
		if not bool(folded.get(p, false)) and p != except_who and bool(acted.get(p, false)):
			acted[p] = false
		i += 1
	_reset_round_agenda()

func _sync_round_target() -> void:
	var mx := 0
	var i := 0
	while i < order.size():
		var p := str(order[i])
		var v := int(bet_this.get(p, 0))
		if v > mx:
			mx = v
		i += 1
	round_target = mx
# ---------- 对外状态查询 ----------
func active_names() -> Array:
	var out := []
	var i := 0
	while i < order.size():
		var p := str(order[i])
		if not bool(folded.get(p, false)):
			out.append(p)
		i += 1
	return out
func cur_player() -> String:
	if phase != "betting" or action_order.size() == 0:
		return ""
	return str(action_order[ptr])
func chips_of(who: String) -> int:
	return int(chips.get(who, 0))
func pot_size() -> int:
	return pot
func bet_of(who: String) -> int:
	return int(bet_this.get(who, 0))
func call_owe(who: String) -> int:
	var owe := round_target - int(bet_this.get(who, 0))
	if owe < 0:
		owe = 0
	if owe > chips_of(who):
		owe = chips_of(who)
	return owe
func can_check(who: String) -> bool:
	if phase != "betting":
		return false
	return int(bet_this.get(who, 0)) >= round_target
func min_raise_to() -> int:
	var v := round_target + bb
	if v < bb:
		v = bb
	return v
func can_raise(who: String) -> bool:
	if phase != "betting":
		return false
	var cap := round_target + chips_of(who)
	return cap >= min_raise_to()
func board_count() -> int:
	return board.size()
func board_remaining() -> int:
	return 5 - board.size()
func hand_name_of(who: String) -> String:
	var ev := evaluate7(_seven_of(who))
	return str(ev.get("name", "?"))
func tiebreak_of(who: String) -> Array:
	var ev := evaluate7(_seven_of(who))
	var tb = ev.get("tiebreak", [])
	return tb as Array
func detail_text() -> String:
	var parts := []
	var i := 0
	while i < order.size():
		var p := str(order[i])
		var tag := ""
		if bool(folded.get(p, false)):
			tag = "（已弃牌）"
		elif bool(all_in.get(p, false)):
			tag = "（已见底）"
		parts.append("%s %d%s" % [p, chips_of(p), tag])
		i += 1
	var board_txt := "未揭示"
	if board.size() > 0:
		var names := []
		var j := 0
		while j < board.size():
			names.append(card_name(int(board[j])))
			j += 1
		board_txt = " ".join(names)
	return "%s｜底池 %d｜公共牌 %s｜%s" % [street_name(street), pot, board_txt, "　".join(parts)]
func my_hand_text(who: String) -> String:
	var hc = hole.get(who)
	if not (hc is Array) or (hc as Array).size() == 0:
		return "（没有底牌）"
	var names := []
	var i := 0
	while i < (hc as Array).size():
		names.append(card_name(int((hc as Array)[i])))
		i += 1
	var extra := ""
	if board.size() >= 3:
		var ev := evaluate7(_seven_of(who))
		extra = " → %s" % str(ev.get("name", "?"))
	return "%s%s" % [" ".join(names), extra]
# ---------- 动作 ----------
func fold(who: String) -> String:
	var chk := _pre_action(who)
	if chk != "":
		return chk
	actor = who
	folded[who] = true
	log_lines.append("%s 弃牌" % who)
	return _finish_action()
func check(who: String) -> String:
	var chk2 := _pre_action(who)
	if chk2 != "":
		return chk2
	actor = who
	if int(bet_this.get(who, 0)) < round_target:
		return "还有 %d 要跟，不能过牌" % (round_target - int(bet_this.get(who, 0)))
	log_lines.append("%s 过牌" % who)
	return _finish_action()
func call(who: String) -> String:
	var chk3 := _pre_action(who)
	if chk3 != "":
		return chk3
	actor = who
	if int(bet_this.get(who, 0)) >= round_target:
		return "下注额已相等，不用跟注（可以过牌）"
	var owe := round_target - int(bet_this.get(who, 0))
	var pay := owe
	var short := false
	if pay > chips_of(who):
		pay = chips_of(who)
		short = true
	if pay == 0:
		return "没有筹码可以跟注"
	chips[who] = chips_of(who) - pay
	bet_this[who] = int(bet_this.get(who, 0)) + pay
	total_bet[who] = int(total_bet.get(who, 0)) + pay
	pot += pay
	if short:
		all_in[who] = true
		log_lines.append("%s 跟注 %d（筹码见底，跟到剩余为止）" % [who, pay])
	else:
		log_lines.append("%s 跟注 %d" % [who, pay])
	_sync_round_target()
	return _finish_action()
# 加注到 amount（本街累计下注额）；不合法时返回原因
func raise_to(who: String, amount: int) -> String:
	var chk4 := _pre_action(who)
	if chk4 != "":
		return chk4
	actor = who
	# cap = 加注上限（最多只能把自己所有筹码推上去）
	var cap := int(bet_this.get(who, 0)) + chips_of(who)
	var legal := round_target + bb     # 本街合法的最小加注额
	if legal > cap:
		legal = cap                    # 筹码不够一个完整加注幅度时，见底额就是合法额
	if amount > cap:
		amount = cap
	if amount <= round_target:
		if amount >= cap:
			return call(who)           # 筹码不够加注 → 按「跟到剩余为止」跟注
		return "加注额至少要 %d（你现在最多能加到 %d）" % [legal, cap]
	if amount < legal:
		return "加注幅度至少要大盲 %d（你现在最多能加到 %d）" % [bb, cap]
	var need := amount - int(bet_this.get(who, 0))
	if need <= 0:
		return "加注额要高于你现在的下注"
	if need > chips_of(who):
		return "加注额超过你剩余的筹码"
	chips[who] = chips_of(who) - need
	bet_this[who] = int(bet_this.get(who, 0)) + need
	total_bet[who] = int(total_bet.get(who, 0)) + need
	pot += need
	if chips_of(who) == 0:
		all_in[who] = true
	round_target = amount
	last_raiser = who
	log_lines.append("%s 加注到 %d%s" % [who, amount, "（全下）" if bool(all_in.get(who, false)) else ""])
	_rebuild_agenda(who)
	return _finish_action()
# 便捷：能过就过，否则跟注
func call_or_check(who: String) -> String:
	if can_check(who):
		return check(who)
	return call(who)
func _pre_action(who: String) -> String:
	if finished or phase != "betting":
		return "现在不能行动（牌局阶段：%s）" % phase
	if action_order.size() == 0 or ptr >= action_order.size():
		return "本街没有待行动的人"
	if who != str(action_order[ptr]):
		return "还没轮到你（当前：%s）" % str(action_order[ptr])
	if bool(folded.get(who, false)):
		return "%s 已经弃牌了" % who
	return ""
# 一次动作收尾：标记「本次动作的人」已行动 → 重算待行动队列 → 判断本街是否结束
# 注意：必须用 actor（动作前记下的名字），不能用 action_order[ptr] ——
# 加注时 _rebuild_agenda() 会重建队列并把 ptr 归零，ptr 已经指到别人了。
func _finish_action() -> String:
	var who := actor
	if who == "":
		return "内部错误：没有记录本次动作的玩家"
	acted[who] = true
	round_agenda.append(who)
	return _advance()
func _advance() -> String:
	_sync_round_order()
	if fold_single() or action_order.size() == 0:
		return _next_street()
	return ""
# 只剩一个未弃牌的人 → 不必摊牌直接结束
func fold_single() -> bool:
	return active_names().size() <= 1
# 还有人能加注吗？（都见底/都跟平时本街已无意义）
func betting_exhausted() -> bool:
	var act := active_names()
	var i := 0
	while i < act.size():
		var p := str(act[i])
		if not bool(all_in.get(p, false)):
			if round_target + chips_of(p) >= min_raise_to():
				return false
		i += 1
	return true
func _next_street() -> String:
	if fold_single():
		var act := active_names()
		if act.size() == 1:
			_go_showdown_single(str(act[0]))
		else:
			_go_showdown_single("")
		return ""
	street += 1
	if street > 3:
		street = 4
		_go_showdown()
		return ""
	_begin_round()
	var i := 0
	while i < order.size():
		if not bool(folded.get(str(order[i]), false)):
			acted[str(order[i])] = false
		i += 1
	_reset_round_agenda()
	_reveal_next()
	if betting_exhausted():
		# 本街没人还能加注（都见底/都跟平）→ 把后面几条街翻完直接摊牌
		_skip_to_showdown()
	return ""
# 都见底时把剩余街发完直接摊牌（不做边池，底池只有一个）
func _skip_to_showdown() -> void:
	while street < 3:
		street += 1
		_begin_round()
		_reveal_next()
	if street < 4:
		street = 4
		_go_showdown()
func _reveal_next() -> void:
	var k := int(STREET_REVEAL[street])
	var base := board.size()
	var i := 0
	while i < k:
		var idx := base + i
		if idx < board_all.size():
			board.append(int(board_all[idx]))
		i += 1
	if k > 0:
		var names := []
		var j := base
		while j < board.size():
			names.append(card_name(int(board[j])))
			j += 1
		log_lines.append("%s：%s" % [street_name(street), " ".join(names)])
# ---------- 摊牌 / 结算 ----------
# 无人跟到的部分退回给下注最多的人（简化版不做边池，避免筹码凭空消失）
func _refund_unmatched() -> void:
	var mx := 0
	var i := 0
	while i < order.size():
		var p := str(order[i])
		var v := int(bet_this.get(p, 0))
		if v > mx:
			mx = v
		i += 1
	var j := 0
	while j < order.size():
		var p2 := str(order[j])
		var back := mx - int(bet_this.get(p2, 0))
		if back > 0:
			chips[p2] = chips_of(p2) + back
			pot -= back
			bet_this[p2] = mx
			log_lines.append("%s 无人跟到的 %d 筹码退回" % [p2, back])
		j += 1
func _seven_of(who: String) -> Array:
	var out := []
	var hc = hole.get(who)
	if hc is Array:
		var i := 0
		while i < (hc as Array).size():
			out.append(int((hc as Array)[i]))
			i += 1
	var j := 0
	while j < board.size():
		out.append(int(board[j]))
		j += 1
	return out
# 让公共牌补齐到 5 张（弃牌提前结束时也用得到）
func _complete_board() -> void:
	var i := board.size()
	while i < 5:
		if i < board_all.size():
			board.append(int(board_all[i]))
		i += 1
func _go_showdown_single(who: String) -> void:
	_complete_board()
	phase = "showdown"
	street = 4
	var wins := []
	if who != "":
		wins.append(who)
	winners = wins
	pay_to_winners(wins)
	_settle()
func _go_showdown() -> void:
	_complete_board()
	phase = "showdown"
	street = 4
	_refund_unmatched()
	var act := active_names()
	var best := {}
	var wins := []
	var i := 0
	while i < act.size():
		var p := str(act[i])
		var ev := evaluate7(_seven_of(p))
		if i == 0:
			best = ev
			wins.append(p)
		else:
			var cm := compare(ev, best)
			if cm > 0:
				best = ev
				wins = [p]
			elif cm == 0:
				wins.append(p)
		i += 1
	winners = wins
	log_lines.append("摊牌：%s" % "、".join(wins))
	if best.size() > 0:
		log_lines.append("最佳牌型：%s（%s）" % [str(best.get("name", "?")), "/".join(tiebreak_names(best))])
	pay_to_winners(wins)
	_settle()
# 平局均分底池；余数按座位顺序给靠前的人。领到的筹码直接进 chips，并把 pot 清零
func pay_to_winners(wins: Array) -> void:
	payouts = {}
	var i := 0
	while i < order.size():
		payouts[str(order[i])] = 0
		i += 1
	if wins.size() == 0 or pot <= 0:
		pot = 0
		return
	var n := wins.size()
	var share := pot / n
	var rem := pot % n
	# wins 已按座位顺序排好（摊牌时按 order 遍历；提前结束时只有一个人）
	# 所以余数（除不尽的部分）给座位靠前的赢家
	var k := 0
	while k < wins.size():
		var p := str(wins[k])
		var amount := share
		if k < rem:
			amount += 1
		payouts[p] = int(payouts.get(p, 0)) + amount
		chips[p] = chips_of(p) + amount
		k += 1
	# 兜底：万一还有没分完的筹码（理论上不会），归座位最前的人，保证筹码守恒
	var left := pot
	for p2 in payouts.keys():
		left -= int(payouts[p2])
	if left > 0:
		var first := str(order[0])
		payouts[first] = int(payouts.get(first, 0)) + left
		chips[first] = chips_of(first) + left
		log_lines.append("余数 %d 归座位最前的 %s" % [left, first])
	pot = 0
func _settle() -> void:
	phase = "done"
	finished = true
	result = {}
	var i := 0
	while i < order.size():
		var p := str(order[i])
		# 领奖时筹码已经进 chips，所以这里只比当前筹码与起手筹码（不再加一次 payouts）
		var delta := chips_of(p) - int(start_chips.get(p, 0))
		var ev := {}
		if not bool(folded.get(p, false)):
			ev = evaluate7(_seven_of(p))
		result[p] = {
			"won": int(payouts.get(p, 0)),
			"chips_delta": delta,
			"points": 0,
			"hand": int(ev.get("rank", -1)),
			"tiebreak": ev.get("tiebreak", []),
			"hand_name": str(ev.get("name", "未参与摊牌")),
			"chips_end": chips_of(p),
			"folded": bool(folded.get(p, false)),
			"all_in": bool(all_in.get(p, false)),
		}
		i += 1
func payouts_map() -> Dictionary:
	return payouts
func winners_list() -> Array:
	return winners
func result_of(who: String) -> Dictionary:
	var r = result.get(who, {})
	if r is Dictionary:
		return r as Dictionary
	return {}
func who_won(who: String) -> bool:
	return winners.has(who)
# 分数增量：每 rate 筹码 = 1 分，逐人四舍五入（rate<=0 时退回默认 100）
func points_deltas(rate: int = DEFAULT_RATE) -> Dictionary:
	var rr := rate
	if rr <= 0:
		rr = DEFAULT_RATE
	var out := {}
	var i := 0
	while i < order.size():
		var p := str(order[i])
		var d := int(result_of(p).get("chips_delta", 0))
		out[p] = round_half_up(float(d) / float(rr))
		i += 1
	return out
func points_of(who: String, rate: int = DEFAULT_RATE) -> int:
	var d := points_deltas(rate)
	return int(d.get(who, 0))
func chips_deltas() -> Dictionary:
	var out := {}
	var i := 0
	while i < order.size():
		var p := str(order[i])
		out[p] = int(result_of(p).get("chips_delta", 0))
		i += 1
	return out
# 全桌筹码总量（含底池）：任何时刻都应等于 人数 × 起手筹码
func chips_total() -> int:
	var sum := pot
	var i := 0
	while i < order.size():
		sum += chips_of(str(order[i]))
		i += 1
	return sum
func chips_sum_only() -> int:
	var sum := 0
	var i := 0
	while i < order.size():
		sum += chips_of(str(order[i]))
		i += 1
	return sum
func hand_result_text() -> String:
	var pts := points_deltas()
	var parts := []
	var i := 0
	while i < order.size():
		var p := str(order[i])
		var r := result_of(p)
		parts.append("%s %d 筹码 → %d 分（%s）" % [p, int(r.get("chips_delta", 0)),
			int(pts.get(p, 0)), str(r.get("hand_name", "?"))])
		i += 1
	return "；".join(parts)
