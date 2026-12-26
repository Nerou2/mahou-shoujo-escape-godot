extends Node

# 逃出地上工厂 · 联机桌游拓展（记分 + 罚拘束）
# 玩法：接7 / 吹牛（剩 N 张牌 = N 分）；德扑（筹码换算）
# 罚则：输家从「未穿」的拘束里挑，使总价值 >= 自己的分数，当场穿上
# 复用原包能力：body.sample_options 只列可穿种类；复合拘束走专用流程；解除用完整链（绝不上死锁）

var api

# 默认分值表（可在「规则与分值表」页改，存在 user://modforge/data/<id>/table.json）
var table := {
	"BLINDFOLD": 1, "BALL_GAG": 1, "BIT_GAG": 1, "FINE_ROPE": 1,
	"HARNESS_GAG": 2, "COLLAR": 2, "TOE_CUFFS": 2, "FINGER_CUFFS": 2,
	"BELT": 2, "FINE_BELT": 2, "CROTCH_BELT": 2, "TAPE_SEPARATE": 2, "TAPE_TOGETHER": 2,
	"HANDCUFFS": 3, "ROPE": 3,
	"LEATHER_ANKLE_CUFFS": 4, "CROTCH_ROPE": 4,
	"SHORT_ANKLE_SHACKLES": 5, "ANKLE_SHACKLES": 5, "THIGH_RING": 5, "HIGH_HEELS": 5,
	"ARMBINDER": 6, "SHOULDER_STRAP": 6, "REINFORCED_ARMBINDER": 6,
	"UPPER_ROPE": 8, "REINFORCEMENT_BELT": 8,
	"LATEX_SUIT": 10,
	"VIBRATION_RING": 6, "TENSION_RING": 6, "VIBRATION_EGG": 6,
}

# 各部位可穿的种类（sample_options 拿不到时的兜底，0.3.13 实测表）
var fallback_slots := {
	"eyes": ["BLINDFOLD"],
	"mouth": ["BALL_GAG", "HARNESS_GAG", "BIT_GAG"],
	"neck": ["COLLAR"],
	"armbinder": ["ARMBINDER", "REINFORCED_ARMBINDER"],
	"mid_upper_arm": ["ROPE"], "above_elbow": ["ROPE"], "below_elbow": ["ROPE"], "mid_forearm": ["ROPE"],
	"wrist": ["HANDCUFFS", "ROPE"],
	"palm": ["FINE_ROPE"],
	"fingers": ["FINE_ROPE", "FINGER_CUFFS"],
	"tape_left": ["TAPE_SEPARATE"], "tape_together": ["TAPE_TOGETHER"],
	"suit": ["LATEX_SUIT"],
	"sole": ["FINE_ROPE"], "toes": ["TOE_CUFFS", "FINE_ROPE"], "footwear": ["HIGH_HEELS"],
	"rope_shoulder_left": ["UPPER_ROPE"], "rope_shoulder_right": ["UPPER_ROPE"],
	"egg_1": ["VIBRATION_EGG"], "egg_2": ["VIBRATION_EGG"], "egg_3": ["VIBRATION_EGG"],
	"thigh_root": ["THIGH_RING"],
}

var board := {}          # 名字 -> {pts, paid, note}
var pick_player := ""    # 罚拘束页当前选中的玩家
var sel_total := 0       # 本次已选总值
var sev = null           # sevens.gd 脚本
var sev_game = null      # 当前牌局
var sev_me := ""
var cheat = null         # cheat.gd 脚本
var cheat_game = null    # 当前吹牛牌局
var cheat_me := ""
var cheat_sel := []      # 已选要扣着出的牌
var cheat_claim := 0     # 声明的点数 rank 0..12
var holdem = null        # holdem.gd 脚本
var holdem_game = null   # 当前德扑牌局
var hme := ""            # 德扑页的「我是谁」
var hm_msg := ""         # 德扑页最近一条动作 / 入账提示
var hm_settled := false  # 本局是否已经入账（防重复记账）
var mf_sub: VBoxContainer = null
var mf_which := 0
var mf_debug := false

const CH_RANKS := ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]

func mod_init(a) -> void:
	api = a
	_load_all()
	api.log("boardgame kit loaded")
	api.add_tab("★桌游·记分与牌桌", func(page): _tab_main(page))

func _load_all() -> void:
	var t = api.load_json("table")
	if t is Dictionary and t.size() > 0:
		for k in t.keys():
			table[str(k)] = int(t[k])
	var b = api.load_json("board")
	if b is Dictionary:
		board = b

func _save_table() -> void:
	api.save_json("table", table)

func _save_board() -> void:
	api.save_json("board", board)

# ---------------- 通用 ----------------

func _body() -> Node:
	return api.body()

func _kind_int(name: String) -> int:
	var rs = load("res://player/restraint.gd")
	if rs != null:
		var kv = rs.get_script_constant_map().get("Kind")
		if kv is Dictionary and kv.has(name):
			return int(kv[name])
	return -1

func _slots(b: Node) -> Array:
	var out := []
	var sp = b.get("_slot_parents")
	if sp is Array:
		for x in sp:
			out.append(str(x))
	elif sp is PackedStringArray:
		for x in sp:
			out.append(str(x))
	return out

func _options(b: Node, slot: String) -> Array:
	var out := []
	if b.has_method("sample_options"):
		var v = b.call("sample_options", StringName(slot), true)
		if v is Array:
			for k in v:
				var ki := int(k)
				for nm in table.keys():
					if _kind_int(str(nm)) == ki:
						out.append(str(nm))
						break
			if out.size() > 0:
				return out
	if fallback_slots.has(slot):
		for nm2 in fallback_slots[slot]:
			out.append(str(nm2))
	return out

func _worn_slots(b: Node) -> Array:
	var out := []
	var w = b.get("_worn")
	if w is Dictionary:
		for k in w.keys():
			out.append(str(k))
	return out

func _kind_at(b: Node, slot: String) -> String:
	var w = b.get("_worn")
	if not (w is Dictionary):
		return ""
	var key := StringName(slot)
	if not w.has(key):
		return ""
	var it = w[key]
	if it == null:
		return ""
	var kd = it.get("kind")
	if kd == null:
		return ""
	for nm in table.keys():
		if _kind_int(str(nm)) == int(kd):
			return str(nm)
	return "kind#" + str(int(kd))

func _equip(b: Node, slot: String, name: String) -> bool:
	var ki := _kind_int(name)
	if ki < 0:
		api.notify("未知种类：" + name)
		return false
	if name == "UPPER_ROPE" and b.has_method("equip_upper_rope"):
		b.call("equip_upper_rope", 0, 0, 2, 0.8, false)
	elif name == "VIBRATION_EGG" and b.has_method("equip_egg"):
		var site := StringName("anus_inner")
		if slot.begins_with("egg_2") or slot.begins_with("egg_3"):
			site = StringName("vagina_inner")
		b.call("equip_egg", site)
	elif name == "THIGH_RING" and b.has_method("wear_garter"):
		b.call("wear_garter")
	elif b.has_method("equip_binding"):
		b.call("equip_binding", StringName(slot), ki, false, false, false, false, 0.8)
	else:
		return false
	if b.has_method("_refresh_equipment"):
		b.call("_refresh_equipment")
	return true

func _clear_slot(b: Node, slot: String) -> void:
	if b.has_method("unlock"):
		b.call("unlock", StringName(slot))
	if b.has_method("take_off"):
		b.call("take_off", StringName(slot))
	if b.has_method("remove_sample_tape_pair"):
		b.call("remove_sample_tape_pair")
	if b.has_method("_erase_equipment"):
		b.call("_erase_equipment", StringName(slot), true)
	if b.has_method("_refresh_equipment"):
		b.call("_refresh_equipment")

# ---------------- ① 牌局记分 ----------------

# v1.2.1：手牌区 = 固定高度的 ScrollContainer + 内部 HFlowContainer（自动折行、内部可滚动）
# 说明：2 人各 26 张时行数超过可视高度，靠内部滚动条能翻到每一张，不会溢出窗口下沿。
# 高度取 120 逻辑像素、垂直方向 SHRINK_BEGIN：手牌只占这么多，下面的按钮行不会被挤到窗口外。
# v1.3.0：加一个可选高度参数（德扑只有 2 张底牌 + 5 张公共牌 → 用矮一点的行内牌区），
#         并把横向改成 EXPAND_FILL，这样放进 HBoxContainer（「公共牌：」「我的手牌：」那一行）也能撑满剩余宽度。
#         注意：面板比窗口宽，行内**不能**有 EXPAND 子控件，否则会把后面的按钮挤到窗口右边看不见 ——
#         所以还要一个 expand_h 开关（同一行里两块牌区只能有一块撑开，或者都不撑开、给定宽）。
const HAND_VIEW_H := 120
func _hand_scroll(parent: Node, view_h: int = HAND_VIEW_H, expand_h: bool = true) -> HFlowContainer:
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, view_h)
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.clip_contents = true
	sc.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL if expand_h else Control.SIZE_FILL
	parent.add_child(sc)
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	sc.add_child(flow)
	return flow

func _pts(name: String) -> int:
	var rec = board.get(name)
	if rec is Dictionary:
		return int(rec.get("pts", 0))
	return 0

func _paid(name: String) -> int:
	var rec = board.get(name)
	if rec is Dictionary:
		return int(rec.get("paid", 0))
	return 0

func _pending(name: String) -> int:
	var v := _pts(name) - _paid(name)
	return v if v > 0 else 0

func _add_player(name: String, pts: int) -> void:
	if name.strip_edges() == "":
		api.notify("名字不能为空")
		return
	var rec = board.get(name)
	if not (rec is Dictionary):
		rec = {"pts": 0, "paid": 0}
		board[name] = rec
	rec["pts"] = int(rec.get("pts", 0)) + pts
	_save_board()

func _tab_score(page: VBoxContainer) -> void:
	for c in page.get_children():
		c.queue_free()
	var head := Label.new()
	head.text = "牌局记分（接7 / 吹牛：剩 N 张 = N 分；德扑：筹码换算）"
	head.add_theme_font_size_override("font_size", 21)
	page.add_child(head)
	var tip := Label.new()
	tip.text = "打完牌由房主报结果，各人在这里录入。分数累计到「罚拘束」页去还。"
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(tip)

	var nm := LineEdit.new()
	nm.placeholder_text = "玩家名字（或你的名字）"
	page.add_child(nm)
	var pts := LineEdit.new()
	pts.placeholder_text = "本局分数（接7/吹牛填剩余牌数；德扑填筹码）"
	page.add_child(pts)
	var conv_lab := Label.new()
	conv_lab.text = "德扑换算：多少筹码 = 1 分"
	page.add_child(conv_lab)
	var conv := LineEdit.new()
	conv.text = "100"
	conv.placeholder_text = "德扑换算：多少筹码 = 1 分"
	page.add_child(conv)

	var box := VBoxContainer.new()
	page.add_child(box)

	var add_row := HBoxContainer.new()
	page.add_child(add_row)

	var add := Button.new()
	add.text = "录入"
	add.custom_minimum_size = Vector2(160, 46)
	add.pressed.connect(func():
		var n := nm.text.strip_edges()
		var raw := int(float(pts.text)) if pts.text.strip_edges() != "" else 0
		var rate := int(float(conv.text)) if conv.text.strip_edges() != "" else 100
		if rate < 1:
			rate = 1
		var v := raw
		if raw >= 100:
			v = int(ceil(float(raw) / float(rate)))
			api.notify("按 %d:1 换算 → %d 分" % [rate, v])
		_add_player(n, v)
		nm.text = ""
		pts.text = ""
		_refresh_board(box))
	add_row.add_child(add)

	_refresh_board(box)

func _refresh_board(box: VBoxContainer) -> void:
	for c in box.get_children():
		c.queue_free()
	if board.size() == 0:
		var l := Label.new()
		l.text = "还没有记录。上面填名字 + 分数点「录入」。"
		box.add_child(l)
		return
	for name in board.keys():
		var rec = board[name]
		var row := HBoxContainer.new()
		box.add_child(row)
		var txt := "%s：累计 %d 分，已还 %d，欠 %d" % [str(name), _pts(str(name)), _paid(str(name)), _pending(str(name))]
		var l2 := Label.new()
		l2.text = txt
		l2.custom_minimum_size = Vector2(420, 0)
		row.add_child(l2)
		var b1 := Button.new()
		b1.text = "本局+1"
		b1.pressed.connect(func(): _add_player(str(name), 1); _refresh_board(box))
		row.add_child(b1)
		var b2 := Button.new()
		b2.text = "清零"
		b2.pressed.connect(func(): board.erase(str(name)); _save_board(); _refresh_board(box))
		row.add_child(b2)

# ---------------- ② 罚拘束 ----------------

func _tab_penalty(page: VBoxContainer) -> void:
	for c in page.get_children():
		c.queue_free()
	var head := Label.new()
	head.text = "罚拘束（总价值 ≥ 分数）"
	head.add_theme_font_size_override("font_size", 21)
	page.add_child(head)
	var info := Label.new()
	info.text = "选一个玩家 → 只列出「该部位能穿」的拘束 → 挑够分数 → 穿上即结算。"
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(info)

	var list_box := VBoxContainer.new()
	page.add_child(list_box)

	var picker := OptionButton.new()
	for name in board.keys():
		picker.add_item(str(name))
	if pick_player != "" and board.has(pick_player):
		for i in range(picker.item_count):
			if picker.get_item_text(i) == pick_player:
				picker.select(i)
	picker.item_selected.connect(func(i):
		pick_player = picker.get_item_text(i)
		sel_total = 0
		_refresh_penalty(list_box, info))
	page.add_child(picker)

	var do_btn := Button.new()
	do_btn.text = "穿上已选（并结算）"
	do_btn.custom_minimum_size = Vector2(0, 48)
	do_btn.pressed.connect(func():
		var b := _body()
		if b == null:
			api.notify("先进入游戏")
			return
		if not board.has(pick_player):
			api.notify("先选玩家")
			return
		var need := _pending(pick_player)
		if sel_total < need:
			api.notify("还差 %d 分（已选 %d / 需要 %d）" % [need - sel_total, sel_total, need])
			return
		var rec = board[pick_player]
		rec["paid"] = int(rec.get("paid", 0)) + sel_total
		_save_board()
		api.notify("%s 已还清 %d 分（多穿的部分算利息）" % [pick_player, sel_total])
		sel_total = 0
		_refresh_penalty(list_box, info))
	page.add_child(do_btn)

	var strip := Button.new()
	strip.text = "全部脱下（玩家自愿时用）"
	strip.custom_minimum_size = Vector2(0, 44)
	strip.pressed.connect(func():
		var b := _body()
		if b == null:
			api.notify("先进入游戏")
			return
		var w := _worn_slots(b)
		for s in w:
			_clear_slot(b, s)
		api.notify("已脱下 %d 件" % w.size())
		_refresh_penalty(list_box, info))
	page.add_child(strip)

	_refresh_penalty(list_box, info)

func _refresh_penalty(list_box: VBoxContainer, info: Label) -> void:
	for c in list_box.get_children():
		c.queue_free()
	var b := _body()
	if b == null:
		info.text = "还没进入游戏（标题界面读不到身体）"
		return
	if pick_player == "":
		info.text = "上面选一个玩家；没有玩家先去「牌局记分」录入。"
		return
	info.text = "%s：欠 %d 分；本次已选 %d 分" % [pick_player, _pending(pick_player), sel_total]
	var worn := _worn_slots(b)
	for slot in _slots(b):
		var opts := _options(b, slot)
		if opts.size() == 0:
			continue
		var already := _kind_at(b, slot)
		var row := HBoxContainer.new()
		list_box.add_child(row)
		var lab := Label.new()
		lab.custom_minimum_size = Vector2(200, 0)
		if already != "":
			lab.text = "[%s] 已穿 %s" % [slot, already]
		else:
			lab.text = "[" + slot + "]"
		row.add_child(lab)
		for nm in opts:
			var val := int(table.get(str(nm), 1))
			var btn := Button.new()
			if already == str(nm):
				btn.text = "%s(%d) 脱下" % [str(nm), val]
			else:
				btn.text = "%s(%d)" % [str(nm), val]
			btn.pressed.connect(func():
				var bb := _body()
				if bb == null:
					return
				if _kind_at(bb, slot) == str(nm):
					_clear_slot(bb, slot)
					sel_total = max(0, sel_total - val)
				else:
					if _equip(bb, slot, str(nm)):
						sel_total += val
				_refresh_penalty(list_box, info))
			row.add_child(btn)

# ---------------- ③ 规则与分值表 ----------------

func _tab_rules(page: VBoxContainer) -> void:
	for c in page.get_children():
		c.queue_free()
	var head := Label.new()
	head.text = "规则 / 分值表（可改）"
	head.add_theme_font_size_override("font_size", 21)
	page.add_child(head)
	var rules := Label.new()
	rules.text = ("接7（Sevens）：打不出去，手里剩 N 张 = N 分。\n"
		+ "吹牛（Cheat）：整副 52 张发完；轮到你扣着出 1–4 张 + 声明一个点数，下家可「抓」；抓对有假 → 出牌者吃整堆，全对 → 抓的人吃整堆；先出完手牌者胜，其余剩 N 张 = N 分。\n"
		+ "德扑：输掉的筹码按换算（默认 100 筹码 = 1 分）。\n"
		+ "罚则：输家从未穿的拘束里挑，总价值 ≥ 分数，当场穿上；多穿的不退。\n"
		+ "本插件复用原包的「可穿种类」查询与挣脱规则：允许挣扎、允许用工具，绝不上死锁。")
	rules.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(rules)

	var box := VBoxContainer.new()
	page.add_child(box)
	for nm in table.keys():
		var row := HBoxContainer.new()
		box.add_child(row)
		var l := Label.new()
		l.text = str(nm)
		l.custom_minimum_size = Vector2(260, 0)
		row.add_child(l)
		var e := LineEdit.new()
		e.text = str(int(table[nm]))
		e.custom_minimum_size = Vector2(90, 0)
		row.add_child(e)
		var save := Button.new()
		save.text = "改"
		save.pressed.connect(func():
			table[str(nm)] = int(float(e.text))
			_save_table()
			api.notify("%s = %s" % [str(nm), e.text]))
		row.add_child(save)
	var reset := Button.new()
	reset.text = "恢复默认分值表"
	reset.custom_minimum_size = Vector2(0, 44)
	reset.pressed.connect(func():
		var d = api.load_json("table_default")
		api.notify("（默认表已在代码里；如需重置请手动改回或删 user://modforge/data 下的 table.json）"))
	page.add_child(reset)

# ---------------- ④ 接7 牌桌（同种子 → 同一副牌） ----------------

func _load_sevens():
	if sev != null:
		return sev
	var path: String = str(api.cache_dir()) + "sevens.gd"
	if not FileAccess.file_exists(path):
		return null
	sev = load(path)
	return sev

func _tab_sevens(page: VBoxContainer) -> void:
	for c in page.get_children():
		c.queue_free()
	var head := Label.new()
	head.text = "接7 牌桌（房主报种子 → 同一副牌）"
	head.add_theme_font_size_override("font_size", 19)
	page.add_child(head)
	var seed_tip := Label.new()
	seed_tip.text = "留空会本机生成一颗 6 位种子，报给其他人一起输。"
	seed_tip.add_theme_font_size_override("font_size", 13)
	seed_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(seed_tip)
	var info := Label.new()
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var hand_box := VBoxContainer.new()

	# A3：下拉放最上面（弹窗向下展开，不会被窗口下沿裁掉）
	var who_row := HBoxContainer.new()
	page.add_child(who_row)
	var who_lab := Label.new()
	who_lab.text = "我是谁："
	who_row.add_child(who_lab)
	var who := OptionButton.new()
	var ui_names := []
	for nm in board.keys():
		ui_names.append(str(nm))
	if ui_names.size() == 0:
		# A2：没有玩家时不显示空药丸
		var no_p := Label.new()
		no_p.text = "（还没有玩家 —— 先去「牌局记分」录入玩家，回来这里才有手牌）"
		no_p.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		who_row.add_child(no_p)
		sev_me = ""
	else:
		if sev_me == "" or not ui_names.has(sev_me):
			sev_me = str(ui_names[0])
		var ui_idx := 0
		for i in range(ui_names.size()):
			who.add_item(str(ui_names[i]))
			if str(ui_names[i]) == sev_me:
				ui_idx = i
		who.select(ui_idx)
		who.item_selected.connect(func(i):
			sev_me = who.get_item_text(i)
			_sevens_redraw(hand_box, info))
		who_row.add_child(who)

	var seed_edit := LineEdit.new()
	seed_edit.placeholder_text = "种子（6 位数字；留空则本机生成一颗，报给大家）"
	page.add_child(seed_edit)

	# v1.2.1：手牌区提到按钮行**之前**，保证在最常见的窗口高度里一定看得见（面板本身不能滚动）
	page.add_child(hand_box)

	var row := HBoxContainer.new()
	page.add_child(row)
	var start := Button.new()
	start.text = "应用种子 / 开新局"
	start.custom_minimum_size = Vector2(0, 40)
	start.pressed.connect(func():
		var names := []
		for nm2 in board.keys():
			names.append(str(nm2))
		if names.size() < 2:
			api.notify("先在「牌局记分」录入至少 2 个玩家")
			return
		var script = _load_sevens()
		if script == null:
			info.text = "找不到 sevens.gd（安装包不完整？）"
			return
		var s := 0
		if seed_edit.text.strip_edges() == "":
			s = randi() % 900000 + 100000
			seed_edit.text = str(s)
			api.notify("本机生成种子 %d，报给其他人" % s)
		else:
			s = int(float(seed_edit.text))
		var g = script.new()
		g.shuffle(names, s)
		sev_game = g
		# A1（真 bug）：开局后必须有一个确定的「我是谁」，否则手牌永远不显示、提示自相矛盾
		if sev_me == "" or not g.order.has(sev_me):
			sev_me = str(g.order[0])
		for i in range(who.item_count):
			if who.get_item_text(i) == sev_me:
				who.select(i)   # 已选中项再 select 不会发 item_selected，所以要手动同步
				break
		api.notify("已开局：种子 %d，牌堆指纹 %s　我是 %s" % [s, g.fingerprint(), sev_me])
		_sevens_redraw(hand_box, info))
	row.add_child(start)

	var passb := Button.new()
	passb.text = "过"
	passb.custom_minimum_size = Vector2(0, 40)
	passb.pressed.connect(func():
		if sev_game == null:
			api.notify("先开一局")
			return
		var r: String = sev_game.pass_turn(sev_me)
		if r != "":
			api.notify(r)
		_sevens_redraw(hand_box, info))
	row.add_child(passb)

	var fin := Button.new()
	fin.text = "结算并入账"
	fin.custom_minimum_size = Vector2(0, 40)
	fin.pressed.connect(func():
		if sev_game == null:
			api.notify("先开一局")
			return
		var res: Dictionary = sev_game.settle()
		for nm3 in res.keys():
			var v := int(res[nm3])
			if v > 0:
				_add_player(str(nm3), v)
		api.notify("已入账：%s（剩牌=分数）" % str(res))
		_sevens_redraw(hand_box, info))
	row.add_child(fin)

	page.add_child(info)
	_sevens_redraw(hand_box, info)

func _sevens_redraw(hand_box: VBoxContainer, info: Label) -> void:
	for c in hand_box.get_children():
		c.queue_free()
	if sev_game == null:
		info.text = "还没开局：输入/生成种子后点「应用种子 / 开新局」。\n规则：某花色 7 先出，之后按大小上下接；接不上点「过」。"
		return
	var counts := []
	for nm in sev_game.order:
		var h = sev_game.hands[nm]
		var n: int = h.size() if h is Array else 0
		counts.append("%s:%d张" % [str(nm), n])
	info.text = "种子 %d　指纹 %s　轮到 %s\n桌面：%s\n各家：%s" % [
		sev_game.seed_value, sev_game.fingerprint(), sev_game.cur_player(),
		sev_game.table_text(), "　".join(counts)]
	if sev_game.finished:
		var l0 := Label.new()
		l0.text = "本局结束（先出完者胜）→ 点「结算并入账」把剩牌记成分数"
		hand_box.add_child(l0)
		return
	if sev_me == "" or not sev_game.hands.has(sev_me):
		var l1 := Label.new()
		l1.text = "没有可显示的手牌：先去「牌局记分」录入玩家，再回来上面「我是谁」选一个。"
		hand_box.add_child(l1)
		return
	var hb := _hand_scroll(hand_box)   # v1.2.1：固定高度 ScrollContainer；内部 HFlowContainer 自动折行
	var h = sev_game.hands[sev_me]
	var shown_n := 0
	for c2 in h:
		var cid := int(c2)
		var b := Button.new()
		b.text = sevens_name(cid)
		b.custom_minimum_size = Vector2(52, 28)   # 别挤在一起
		if not sev_game.legal(sev_me, cid):
			b.disabled = true
		b.pressed.connect(func():
			var r: String = sev_game.play(sev_me, cid)
			if r != "":
				api.notify(r)
			_sevens_redraw(hand_box, info))
		hb.add_child(b)
		shown_n += 1
	var mine := Label.new()
	if not sev_game.any_legal(sev_me):
		mine.text = "手牌 %d 张（可上下滚动）· 你没有能接的牌 → 点「过」" % shown_n
	else:
		mine.text = "手牌 %d 张（可上下滚动）· 灰色的是现在接不上的牌" % shown_n
	hand_box.add_child(mine)

func sevens_name(cid: int) -> String:
	var suits := ["♠", "♥", "♦", "♣"]
	var ranks := ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
	return suits[int(cid) / 13] + ranks[int(cid) % 13]

# ---------------- 单一标签 + 页内子页（标签栏只多 1 格，避免被 21 页挤到最右边） ----------------

func _tab_main(page: VBoxContainer) -> void:
	for c in page.get_children():
		c.queue_free()
	var head := Label.new()
	head.text = "★逃出地上工厂 · 联机桌游（记分 / 罚拘束 / 接7 / 吹牛 / 德扑）"
	head.add_theme_font_size_override("font_size", 21)
	page.add_child(head)
	var row := HBoxContainer.new()
	page.add_child(row)
	mf_sub = VBoxContainer.new()
	page.add_child(mf_sub)
	var names := ["游戏列表", "牌局记分", "罚拘束", "规则与分值表", "接7 牌桌", "吹牛 Cheat", "德扑 Hold'em"]
	for i in range(names.size()):
		var b := Button.new()
		b.text = names[i]
		b.custom_minimum_size = Vector2(0, 44)
		var idx: int = i
		b.pressed.connect(func():
			mf_which = idx
			_mf_show())
		row.add_child(b)
	_mf_show()

func _tab_games(page: VBoxContainer) -> void:
	for c in page.get_children():
		c.queue_free()
	var head := Label.new()
	head.text = "游戏列表（点一个进去）"
	head.add_theme_font_size_override("font_size", 21)
	page.add_child(head)
	var tip := Label.new()
	tip.text = "接7 / 吹牛 Cheat / 德扑 Hold'em 都能用了。三个牌桌都是「房主报种子 → 同一副牌 + 牌堆指纹互核」。"
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(tip)
	var row := HBoxContainer.new()
	page.add_child(row)
	var b1 := Button.new()
	b1.text = "接7 牌桌"
	b1.custom_minimum_size = Vector2(180, 52)
	b1.pressed.connect(func():
		mf_which = 4
		_mf_show())
	row.add_child(b1)
	var b2 := Button.new()
	b2.text = "吹牛 Cheat"
	b2.custom_minimum_size = Vector2(180, 52)
	b2.pressed.connect(func():
		mf_which = 5
		_mf_show())
	row.add_child(b2)
	var b3 := Button.new()
	b3.text = "德扑 Hold'em"
	b3.custom_minimum_size = Vector2(180, 52)
	b3.pressed.connect(func():
		mf_which = 6
		_mf_show())
	row.add_child(b3)

func _mf_show() -> void:
	if mf_sub == null:
		return
	for c in mf_sub.get_children():
		c.queue_free()
	if mf_which == 0:
		_tab_games(mf_sub)
	elif mf_which == 1:
		_tab_score(mf_sub)
	elif mf_which == 2:
		_tab_penalty(mf_sub)
	elif mf_which == 3:
		_tab_rules(mf_sub)
	elif mf_which == 4:
		_tab_sevens(mf_sub)
	elif mf_which == 5:
		_tab_cheat(mf_sub)
	else:
		_tab_holdem(mf_sub)
	if mf_debug:
		call_deferred("_mf_probe")

# 临时几何探针（发布包里 mf_debug=false，只有测试插件把它打开时才输出）
func _mf_probe() -> void:
	var vp := get_viewport()
	if vp != null:
		api.log("PROBE viewport=%s" % str(vp.get_visible_rect().size))
	if mf_sub == null:
		return
	api.log("PROBE mf_sub pos=%s size=%s min=%s" % [str(mf_sub.position), str(mf_sub.size), str(mf_sub.get_combined_minimum_size())])
	var par := mf_sub.get_parent()
	if par != null:
		api.log("PROBE page(%s) pos=%s size=%s min=%s" % [par.get_class(), str(par.position), str(par.size), str(par.get_combined_minimum_size())])
	var i := 0
	for ch in mf_sub.get_children():
		api.log("PROBE  child#%d %s pos=%s size=%s min=%s" % [i, ch.get_class(), str(ch.position), str(ch.size), str(ch.get_combined_minimum_size())])
		i += 1
		if i > 14:
			break

# ---------------- ⑤ 吹牛 Cheat 牌桌（同种子 → 同一副牌） ----------------

func _load_cheat():
	if cheat != null:
		return cheat
	var path: String = str(api.cache_dir()) + "cheat.gd"
	if not FileAccess.file_exists(path):
		return null
	cheat = load(path)
	return cheat

func _cheat_sel_text(sel_lab: Label) -> void:
	if cheat_sel.size() == 0:
		sel_lab.text = "已选 0/4 张：点下面的牌选中要扣着出的牌"
		return
	var parts := []
	for c in cheat_sel:
		parts.append(sevens_name(int(c)))
	sel_lab.text = "已选 %d/4 张：%s" % [cheat_sel.size(), " ".join(parts)]

func _tab_cheat(page: VBoxContainer) -> void:
	for c in page.get_children():
		c.queue_free()
	var head := Label.new()
	head.text = "吹牛 Cheat（扣着出 1–4 张 + 声明点数；下家可以「抓」）"
	head.add_theme_font_size_override("font_size", 17)
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(head)
	# 这些控件在下面的 lambda 里都会被引用 —— 必须先在 lambda 之前声明
	var info := Label.new()
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_font_size_override("font_size", 14)   # 状态行小一号，页面才塞得下（手牌要能露出来）
	var hand_box := VBoxContainer.new()
	var sel_lab := Label.new()
	sel_lab.add_theme_font_size_override("font_size", 14)
	var last_lab := Label.new()
	last_lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	last_lab.add_theme_font_size_override("font_size", 14)
	var acceptb := Button.new()   # v1.2.1：最后一手的二选一 —— 不抓
	var rejectb := Button.new()   # v1.2.1：最后一手的二选一 —— 抓
	var claim_pick := OptionButton.new()
	for ir in range(CH_RANKS.size()):
		claim_pick.add_item(str(CH_RANKS[ir]))
	if cheat_claim < 0 or cheat_claim >= CH_RANKS.size():
		cheat_claim = 0
	claim_pick.select(cheat_claim)
	claim_pick.item_selected.connect(func(i):
		cheat_claim = i
		_cheat_sel_text(sel_lab))

	var who_row := HBoxContainer.new()
	page.add_child(who_row)
	var who_lab := Label.new()
	who_lab.text = "我是谁："
	who_row.add_child(who_lab)
	var who := OptionButton.new()
	var ui_names := []
	for nm in board.keys():
		ui_names.append(str(nm))
	if ui_names.size() == 0:
		var no_p := Label.new()
		no_p.text = "（还没有玩家 —— 先去「牌局记分」录入玩家，回来这里才有手牌）"
		no_p.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		who_row.add_child(no_p)
		cheat_me = ""
		cheat_sel = []
	else:
		if cheat_me == "" or not ui_names.has(cheat_me):
			cheat_me = str(ui_names[0])
			cheat_sel = []
		var ui_idx := 0
		for i in range(ui_names.size()):
			who.add_item(str(ui_names[i]))
			if str(ui_names[i]) == cheat_me:
				ui_idx = i
		who.select(ui_idx)
		who.item_selected.connect(func(i):
			cheat_me = who.get_item_text(i)
			cheat_sel = []
			_cheat_redraw(hand_box, info, sel_lab, claim_pick, last_lab, acceptb, rejectb))
		who_row.add_child(who)

	var seed_edit := LineEdit.new()
	seed_edit.placeholder_text = "种子（6 位数字；留空则本机生成一颗，报给大家）"
	seed_edit.custom_minimum_size = Vector2(0, 38)
	page.add_child(seed_edit)

	# v1.2.1：手牌区紧跟种子框（面板本身不能滚动 → 手牌必须排在按钮/状态之前，否则会被挤到窗口外）
	page.add_child(hand_box)
	var row := HBoxContainer.new()
	page.add_child(row)
	var start := Button.new()
	start.text = "开新局"
	start.custom_minimum_size = Vector2(0, 34)
	start.pressed.connect(func():
		var names := []
		for nm2 in board.keys():
			names.append(str(nm2))
		if names.size() < 2:
			api.notify("先在「牌局记分」录入至少 2 个玩家")
			return
		var script = _load_cheat()
		if script == null:
			info.text = "找不到 cheat.gd（安装包不完整？）"
			return
		var s := 0
		if seed_edit.text.strip_edges() == "":
			s = randi() % 900000 + 100000
			seed_edit.text = str(s)
			api.notify("本机生成种子 %d，报给其他人" % s)
		else:
			s = int(float(seed_edit.text))
		var g = script.new()
		g.shuffle(names, s)
		cheat_game = g
		cheat_sel = []
		if cheat_me == "" or not g.order.has(cheat_me):
			cheat_me = str(g.order[0])
		for i in range(who.item_count):
			if who.get_item_text(i) == cheat_me:
				who.select(i)
				break
		api.notify("已开局：种子 %d，牌堆指纹 %s　我是 %s" % [s, g.fingerprint(), cheat_me])
		_cheat_redraw(hand_box, info, sel_lab, claim_pick, last_lab, acceptb, rejectb))
	row.add_child(start)

	var playb := Button.new()
	playb.text = "出牌"
	playb.custom_minimum_size = Vector2(0, 34)
	playb.pressed.connect(func():
		if cheat_game == null:
			api.notify("先开一局")
			return
		if cheat_game.win_pending():
			api.notify("最后一手：先点「抓」或「不抓（结束本局）」")
			return
		if cheat_sel.size() == 0:
			api.notify("先在下面点 1–4 张要扣着出的牌")
			return
		var take: int = cheat_sel.size()
		var claim: int = cheat_claim
		var r: String = cheat_game.discard(cheat_me, cheat_sel.duplicate(), claim)
		if r != "":
			api.notify(r)
		else:
			api.notify("已扣着出 %d 张，声明 %s" % [take, str(CH_RANKS[claim])])
		cheat_sel = []
		_cheat_redraw(hand_box, info, sel_lab, claim_pick, last_lab, acceptb, rejectb))
	row.add_child(playb)

	var chal := Button.new()
	chal.text = "抓"
	chal.custom_minimum_size = Vector2(0, 34)
	chal.pressed.connect(func():
		if cheat_game == null:
			api.notify("先开一局")
			return
		if cheat_game.win_pending():
			api.notify("最后一手：请用下面那颗「抓」")
			return
		var res = cheat_game.challenge(cheat_me)
		var m := "抓不了"
		if res is Dictionary:
			m = str(res.get("msg", m))
		api.notify(m)
		cheat_sel = []
		_cheat_redraw(hand_box, info, sel_lab, claim_pick, last_lab, acceptb, rejectb))
	row.add_child(chal)

	# v1.2.1：最后一手的二选一（出完牌者的下家才有；平时隐藏）
	acceptb.text = "不抓（结束本局）"
	acceptb.custom_minimum_size = Vector2(0, 34)
	acceptb.visible = false
	acceptb.pressed.connect(func():
		if cheat_game == null:
			api.notify("先开一局")
			return
		var res3 = cheat_game.accept_win(cheat_me)
		var m3 := "现在不是二选一"
		if res3 is Dictionary:
			m3 = str(res3.get("msg", m3))
		api.notify(m3)
		cheat_sel = []
		_cheat_redraw(hand_box, info, sel_lab, claim_pick, last_lab, acceptb, rejectb))
	row.add_child(acceptb)

	rejectb.text = "抓"
	rejectb.custom_minimum_size = Vector2(0, 34)
	rejectb.visible = false
	rejectb.pressed.connect(func():
		if cheat_game == null:
			api.notify("先开一局")
			return
		var res4 = cheat_game.challenge(cheat_me)
		var m4 := "抓不了"
		if res4 is Dictionary:
			m4 = str(res4.get("msg", m4))
		api.notify(m4)
		cheat_sel = []
		_cheat_redraw(hand_box, info, sel_lab, claim_pick, last_lab, acceptb, rejectb))
	row.add_child(rejectb)

	var fin := Button.new()
	fin.text = "结算并入账"
	fin.custom_minimum_size = Vector2(0, 34)
	fin.pressed.connect(func():
		if cheat_game == null:
			api.notify("先开一局")
			return
		var res2: Dictionary = cheat_game.settle()
		for nm3 in res2.keys():
			var v := int(res2[nm3])
			if v > 0:
				_add_player(str(nm3), v)
		api.notify("已入账：%s（剩牌=分数）" % str(res2))
		_cheat_redraw(hand_box, info, sel_lab, claim_pick, last_lab, acceptb, rejectb))
	row.add_child(fin)

	var claim_row := HBoxContainer.new()
	page.add_child(claim_row)
	var claim_lab := Label.new()
	claim_lab.text = "声明点数："
	claim_lab.add_theme_font_size_override("font_size", 14)
	claim_row.add_child(claim_lab)
	claim_row.add_child(claim_pick)
	claim_row.add_child(sel_lab)

	page.add_child(info)
	page.add_child(last_lab)
	_cheat_redraw(hand_box, info, sel_lab, claim_pick, last_lab, acceptb, rejectb)

func _cheat_redraw(hand_box: VBoxContainer, info: Label, sel_lab: Label, claim_pick: OptionButton,
		last_lab: Label, acceptb: Button, rejectb: Button) -> void:
	for c in hand_box.get_children():
		c.queue_free()
	if cheat_game == null:
		info.text = "还没开局：输入/生成种子后点「开新局」。\n规则：整副发完；轮到你扣着出 1–4 张 + 声明点数；下家可以「抓」。"
		last_lab.text = ""
		acceptb.visible = false
		rejectb.visible = false
		_cheat_sel_text(sel_lab)
		return
	var counts := []
	for nm in cheat_game.order:
		var n: int = cheat_game.hand_count(str(nm))
		counts.append("%s:%d张" % [str(nm), n])
	info.text = "轮到 %s　种子 %d　指纹 %s\n桌面：%s　各家：%s" % [
		cheat_game.cur_player(), cheat_game.seed_value, cheat_game.fingerprint(),
		cheat_game.table_text(), "　".join(counts)]
	# v1.2.1：最后一手 —— 轮到的下家二选一；把刚出的牌摊开给他看（现实里也是翻这两张）
	var pend: bool = cheat_game.win_pending() and cheat_game.cur_player() == cheat_me
	acceptb.visible = pend
	rejectb.visible = pend
	if cheat_game.win_pending():
		var face := []
		for c0 in cheat_game.last_cards:
			face.append(sevens_name(int(c0)))
		if pend:
			last_lab.text = "最后一手：%s 出完手牌了（刚出 %s，声明 %s）—— 点「抓」或「不抓（结束本局）」" % [
				cheat_game.pending_winner(), " ".join(face), cheat_game.pile_claim_name()]
		else:
			last_lab.text = "最后一手：%s 出完手牌了；等 %s 选「抓 / 不抓」" % [
				cheat_game.pending_winner(), cheat_game.cur_player()]
	else:
		last_lab.text = ""
	if cheat_game.finished:
		var l0 := Label.new()
		l0.text = "本局结束：%s 胜（先出完手牌）→ 点「结算并入账」把别人的剩牌记成分数" % str(cheat_game.winner)
		hand_box.add_child(l0)
		_cheat_sel_text(sel_lab)
		return
	if cheat_me == "" or not cheat_game.hands.has(cheat_me):
		var l1 := Label.new()
		l1.text = "没有可显示的手牌：先去「牌局记分」录入玩家，再回来上面「我是谁」选一个。"
		hand_box.add_child(l1)
		_cheat_sel_text(sel_lab)
		return
	var hb := _hand_scroll(hand_box)   # v1.2.1：固定高度 ScrollContainer；内部 HFlowContainer 自动折行
	var h = cheat_game.hands[cheat_me]
	for c2 in h:
		var cid := int(c2)
		var b := Button.new()
		b.text = sevens_name(cid)
		b.custom_minimum_size = Vector2(52, 28)
		if pend:
			b.disabled = true   # 二选一时不能出牌
		if cheat_sel.has(cid):
			b.modulate = Color(1.0, 0.85, 0.35)
		b.pressed.connect(func():
			if cheat_sel.has(cid):
				cheat_sel.erase(cid)
			elif cheat_sel.size() >= 4:
				api.notify("一次最多扣着出 4 张")
			else:
				cheat_sel.append(cid)
			_cheat_redraw(hand_box, info, sel_lab, claim_pick, last_lab, acceptb, rejectb))
		hb.add_child(b)
	var cnt_lab := Label.new()
	cnt_lab.text = "手牌 %d 张（可上下滚动）" % cheat_game.hand_count(cheat_me)
	hand_box.add_child(cnt_lab)
	_cheat_sel_text(sel_lab)

# ---------------- ⑥ 德扑 Hold'em 牌桌（同种子 → 同一副牌） ----------------
# v1.3.0：动作作用于**当前行动者** cur_player()，不是「我」 —— 联机玩法是「当前行动者喊牌，
# 各机各自录入同一手」，所以四颗按钮永远对着内核的当前行动者，谁录都一样。
# 内核（holdem.gd）本身不改；这里只做接入、显示与入账。

const HM_STREETS := ["翻牌前", "翻牌", "转牌", "河牌", "摊牌"]

func _load_holdem():
	if holdem != null:
		return holdem
	var path: String = str(api.cache_dir()) + "holdem.gd"
	if not FileAccess.file_exists(path):
		return null
	holdem = load(path)
	return holdem

func _hm_int(txt: String, dflt: int) -> int:
	var t := txt.strip_edges()
	if t == "":
		return dflt
	return int(float(t))

func _hm_street(g) -> String:
	var idx := int(g.street)
	if idx < 0 or idx >= HM_STREETS.size():
		return "?"
	return str(HM_STREETS[idx])

# 只作展示的牌片：长得和接7 / 吹牛的牌一样，点了不做事（公共牌与手牌都不该能点）
func _hm_chip(txt: String, w: int, dim: bool) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(w, 28)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_theme_font_size_override("font_size", 15)
	if dim:
		b.modulate = Color(0.62, 0.62, 0.68)   # ?? = 还没翻
	return b

# 动作统一走这里：作用于 cur_player()，返回的非空字符串就是内核给的拒绝原因
func _hm_do(action: String, amount: int) -> void:
	if holdem_game == null:
		api.notify("先开一局")
		return
	var cur := str(holdem_game.cur_player())
	if cur == "":
		hm_msg = "现在没有人需要行动（本街 / 本局已结束）"
		api.notify("现在没有人需要行动")
		return
	var verb := "过牌"
	var r := ""
	if action == "fold":
		verb = "弃牌"
		r = str(holdem_game.fold(cur))
	elif action == "check":
		verb = "过牌"
		r = str(holdem_game.check(cur))
	elif action == "call":
		verb = "跟注"
		r = str(holdem_game.call(cur))
	else:
		verb = "加注到 %d" % amount
		r = str(holdem_game.raise_to(cur, amount))
	if r != "":
		hm_msg = "录入「%s %s」→ 内核拒绝：%s" % [cur, verb, r]
		api.notify(r)
	else:
		hm_msg = "已录入：%s %s" % [cur, verb]

func _tab_holdem(page: VBoxContainer) -> void:
	for c in page.get_children():
		c.queue_free()
	var refs := {}
	var head := Label.new()
	head.text = "德扑 Hold'em：房主报种子，大家输同一颗 → 同一副牌；动作由当前行动者喊、各机各自录入"
	head.add_theme_font_size_override("font_size", 16)
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(head)

	# 控件都必须在引用它们的 lambda 之前声明（GDScript 的坑）
	# 版面很紧（面板本身不能滚动）：能并排的都并排，保证「公共牌 / 我的手牌 / 动作按钮 / 各家筹码」一定看得见
	# 重要：这一页比窗口宽 —— 行内不要用 EXPAND_FILL，否则会把右边的按钮挤出窗口
	var status := Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_font_size_override("font_size", 14)
	status.custom_minimum_size = Vector2(880, 0)
	status.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var act_lab := Label.new()
	act_lab.add_theme_font_size_override("font_size", 14)
	var msg_lab := Label.new()
	msg_lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg_lab.add_theme_font_size_override("font_size", 12)
	msg_lab.custom_minimum_size = Vector2(430, 0)
	msg_lab.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var win_lab := Label.new()
	win_lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	win_lab.add_theme_font_size_override("font_size", 13)
	win_lab.custom_minimum_size = Vector2(880, 0)
	win_lab.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var hand_lab := Label.new()
	hand_lab.add_theme_font_size_override("font_size", 14)
	hand_lab.custom_minimum_size = Vector2(112, 0)
	var board_lab := Label.new()
	board_lab.text = "公共牌："
	board_lab.add_theme_font_size_override("font_size", 14)
	board_lab.custom_minimum_size = Vector2(96, 0)
	var b_fold := Button.new()
	var b_check := Button.new()
	var b_call := Button.new()
	var b_raise := Button.new()
	var raise_edit := LineEdit.new()
	var rate_edit := LineEdit.new()
	var seed_edit := LineEdit.new()
	var chips_edit := LineEdit.new()
	var sb_edit := LineEdit.new()
	var bb_edit := LineEdit.new()
	var start := Button.new()
	var settle_b := Button.new()

	# ① 「我是谁」下拉 + 种子框 + 开新局 同一行（下拉仍在最上面：弹窗向下展开不会被窗口下沿裁掉）
	#    没有玩家时给提示而不是空药丸
	var top_row := HBoxContainer.new()
	page.add_child(top_row)
	var who_lab := Label.new()
	who_lab.text = "我是谁："
	top_row.add_child(who_lab)
	var who := OptionButton.new()
	var ui_names := []
	for nm in board.keys():
		ui_names.append(str(nm))
	var has_who := false
	if ui_names.size() == 0:
		var no_p := Label.new()
		no_p.text = "（还没有玩家 —— 先去「牌局记分」录入 2–6 个玩家）"
		no_p.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		top_row.add_child(no_p)
		hme = ""
	else:
		has_who = true
		if hme == "" or not ui_names.has(hme):
			hme = str(ui_names[0])
		var ui_idx := 0
		for i in range(ui_names.size()):
			who.add_item(str(ui_names[i]))
			if str(ui_names[i]) == hme:
				ui_idx = i
		who.select(ui_idx)
		top_row.add_child(who)
	seed_edit.placeholder_text = "种子（6 位数字；留空则本机生成一颗，报给大家）"
	seed_edit.custom_minimum_size = Vector2(260, 34)
	top_row.add_child(seed_edit)
	start.text = "应用种子 / 开新局"
	start.custom_minimum_size = Vector2(190, 34)
	top_row.add_child(start)

	# ② 起手筹码 / 小盲 / 大盲
	var blind_row := HBoxContainer.new()
	page.add_child(blind_row)
	var blind_lab := Label.new()
	blind_lab.text = "起手筹码 / 小盲 / 大盲："
	blind_lab.add_theme_font_size_override("font_size", 14)
	blind_row.add_child(blind_lab)
	chips_edit.text = "1000"
	chips_edit.custom_minimum_size = Vector2(84, 32)
	sb_edit.text = "10"
	sb_edit.custom_minimum_size = Vector2(60, 32)
	bb_edit.text = "20"
	bb_edit.custom_minimum_size = Vector2(60, 32)
	blind_row.add_child(chips_edit)
	blind_row.add_child(sb_edit)
	blind_row.add_child(bb_edit)

	# ③ 状态行（≥2 行）：种子/指纹/阶段、轮到谁/底池、各家筹码(本街下注)
	page.add_child(status)

	# ④ 公共牌区（5 张，没翻的 ??）+ 我的手牌（2 张）：同一行，各用 ScrollContainer + HFlowContainer
	#    两块牌区都不撑开（面板比窗口宽），按内容定宽，才不会把彼此推到窗口外
	var cards_row := HBoxContainer.new()
	page.add_child(cards_row)
	cards_row.add_child(board_lab)
	var board_flow := _hand_scroll(cards_row, 36, false)
	board_flow.get_parent().custom_minimum_size = Vector2(300, 36)
	hand_lab.text = "我的手牌："
	cards_row.add_child(hand_lab)
	var hand_flow := _hand_scroll(cards_row, 36, false)
	hand_flow.get_parent().custom_minimum_size = Vector2(152, 36)

	# ⑥ 动作行：标签 + 四颗按钮都作用于「当前行动者」
	var act_row := HBoxContainer.new()
	page.add_child(act_row)
	act_row.add_child(act_lab)
	b_fold.custom_minimum_size = Vector2(84, 34)
	b_check.custom_minimum_size = Vector2(84, 34)
	b_call.custom_minimum_size = Vector2(128, 34)
	b_raise.custom_minimum_size = Vector2(148, 34)
	raise_edit.custom_minimum_size = Vector2(96, 32)
	act_row.add_child(b_fold)
	act_row.add_child(b_check)
	act_row.add_child(b_call)
	act_row.add_child(b_raise)
	act_row.add_child(raise_edit)

	# ⑦ 提示行 + 结算并入账（换算率可改，默认 100 筹码 = 1 分）同一行
	var foot_row := HBoxContainer.new()
	page.add_child(foot_row)
	foot_row.add_child(msg_lab)
	var rate_lab := Label.new()
	rate_lab.text = "换算(筹码/分)："
	rate_lab.add_theme_font_size_override("font_size", 13)
	foot_row.add_child(rate_lab)
	rate_edit.text = "100"
	rate_edit.custom_minimum_size = Vector2(80, 32)
	foot_row.add_child(rate_edit)
	settle_b.text = "结算并入账"
	settle_b.custom_minimum_size = Vector2(160, 34)
	foot_row.add_child(settle_b)
	page.add_child(win_lab)

	# ⑧ 重开页面时回填上一次开局的参数（切页不丢状态）
	if holdem_game != null:
		seed_edit.text = str(int(holdem_game.seed_value))
		chips_edit.text = str(int(holdem_game.start_chips[str(holdem_game.order[0])]))
		sb_edit.text = str(int(holdem_game.sb))
		bb_edit.text = str(int(holdem_game.bb))

	refs["status"] = status
	refs["board"] = board_flow
	refs["hand"] = hand_flow
	refs["hand_lab"] = hand_lab
	refs["act_lab"] = act_lab
	refs["fold"] = b_fold
	refs["check"] = b_check
	refs["call"] = b_call
	refs["raise"] = b_raise
	refs["raise_edit"] = raise_edit
	refs["rate_edit"] = rate_edit
	refs["msg"] = msg_lab
	refs["win"] = win_lab

	if has_who:
		who.item_selected.connect(func(i):
			hme = who.get_item_text(i)
			_holdem_view(refs))

	start.pressed.connect(func():
		var names := []
		for nm2 in board.keys():
			names.append(str(nm2))
		if names.size() < 2:
			hm_msg = "先在「牌局记分」录入 2–6 个玩家"
			api.notify(hm_msg)
			_holdem_view(refs)
			return
		if names.size() > 6:
			hm_msg = "德扑最多 6 人（现在 %d 人，先去「牌局记分」把多余的清零）" % names.size()
			api.notify(hm_msg)
			_holdem_view(refs)
			return
		var script = _load_holdem()
		if script == null:
			hm_msg = "找不到 holdem.gd（安装包不完整？）"
			api.notify(hm_msg)
			_holdem_view(refs)
			return
		var chips_v := _hm_int(chips_edit.text, 1000)
		var sb_v := _hm_int(sb_edit.text, 10)
		var bb_v := _hm_int(bb_edit.text, 20)
		var s := 0
		if seed_edit.text.strip_edges() == "":
			s = randi() % 900000 + 100000
			seed_edit.text = str(s)
			api.notify("本机生成种子 %d，报给其他人" % s)
		else:
			s = int(float(seed_edit.text))
		var g = script.new()
		var err: String = g.start(names, s, chips_v, sb_v, bb_v)
		if err != "":
			hm_msg = "开局失败：" + err
			api.notify(err)
			_holdem_view(refs)
			return
		holdem_game = g
		hm_settled = false
		if hme == "" or not g.order.has(hme):
			hme = str(g.order[0])
		for i in range(who.item_count):
			if who.get_item_text(i) == hme:
				who.select(i)   # 已选中项再 select 不会发 item_selected，所以手动同步
				break
		hm_msg = "已开局：种子 %d，牌堆指纹 %s　我是 %s" % [s, g.fingerprint(), hme]
		api.notify(hm_msg)
		_holdem_view(refs))

	b_fold.pressed.connect(func():
		_hm_do("fold", 0)
		_holdem_view(refs))
	b_check.pressed.connect(func():
		_hm_do("check", 0)
		_holdem_view(refs))
	b_call.pressed.connect(func():
		_hm_do("call", 0)
		_holdem_view(refs))
	b_raise.pressed.connect(func():
		var amt := _hm_int(raise_edit.text, 0)
		_hm_do("raise", amt)
		_holdem_view(refs))

	settle_b.pressed.connect(func():
		if holdem_game == null:
			hm_msg = "先开一局"
			api.notify(hm_msg)
			_holdem_view(refs)
			return
		if not bool(holdem_game.finished):
			hm_msg = "本局还没结束（阶段 %s），打完摊牌再入账" % _hm_street(holdem_game)
			api.notify(hm_msg)
			_holdem_view(refs)
			return
		if hm_settled:
			hm_msg = "这一局已经入账过了（点「应用种子 / 开新局」再记下一局）"
			api.notify(hm_msg)
			_holdem_view(refs)
			return
		var rate := _hm_int(rate_edit.text, 100)
		if rate < 1:
			rate = 1
		var dl: Dictionary = holdem_game.points_deltas(rate)
		var cnt := 0
		for nm5 in dl.keys():
			var v := int(dl[nm5])
			if v != 0:
				_add_player(str(nm5), v)   # 只记非零，和接7 / 吹牛一致
				cnt += 1
		hm_settled = true
		hm_msg = "已入账 %d 人：%s（%d 筹码 = 1 分）" % [cnt, str(dl), rate]
		api.notify(hm_msg)
		_holdem_view(refs))

	_holdem_view(refs)

func _holdem_view(refs: Dictionary) -> void:
	# refs 里存的是控件引用，取出来时统一用「as」转成具体类型（动态取值不要用 :=）
	var status := refs["status"] as Label
	var board_flow := refs["board"] as HFlowContainer
	var hand_flow := refs["hand"] as HFlowContainer
	var hand_lab := refs["hand_lab"] as Label
	var act_lab := refs["act_lab"] as Label
	var b_fold := refs["fold"] as Button
	var b_check := refs["check"] as Button
	var b_call := refs["call"] as Button
	var b_raise := refs["raise"] as Button
	var raise_edit := refs["raise_edit"] as LineEdit
	var rate_edit := refs["rate_edit"] as LineEdit
	var msg_lab := refs["msg"] as Label
	var win_lab := refs["win"] as Label
	for c in board_flow.get_children():
		c.queue_free()
	for c2 in hand_flow.get_children():
		c2.queue_free()
	if holdem_game == null:
		status.text = ("还没开局：输入种子（留空则本机生成一颗）后点「应用种子 / 开新局」。\n"
			+ "2–6 人；每人 2 张底牌 + 公共牌 5 张；单底池、不做全下边池；摊牌 7 选 5 比大小。")
		act_lab.text = "当前行动：（还没开局）"
		hand_lab.text = "我的手牌："
		msg_lab.text = hm_msg
		win_lab.text = ""
		b_fold.disabled = true
		b_check.disabled = true
		b_call.disabled = true
		b_raise.disabled = true
		raise_edit.text = ""
		var i0 := 0
		while i0 < 5:
			board_flow.add_child(_hm_chip("??", 52, true))   # 没翻的公共牌位
			i0 += 1
		hand_flow.add_child(_hm_chip("—", 52, true))
		return
	var g = holdem_game
	var cur := str(g.cur_player())
	var counts := []
	for nm in g.order:
		var p := str(nm)
		var tag := ""
		if bool(g.folded.get(p, false)):
			tag = "已弃"
		elif bool(g.all_in.get(p, false)):
			tag = "已见底"
		counts.append("%s %d(%d)%s" % [p, int(g.chips_of(p)), int(g.bet_of(p)), tag])
	var line2 := ""
	if cur == "":
		line2 = "轮到：（没有人需要行动）　底池 %d" % int(g.pot_size())
	else:
		var me_note := ""
		if cur == hme:
			me_note = "（就是你）"
		line2 = "轮到 %s%s　底池 %d　本街需跟到 %d" % [cur, me_note, int(g.pot_size()), int(g.round_target)]
	if bool(g.finished):
		# 结束后用 2 行（把纵向空间让给下面的摊牌结果行）
		status.text = "种子 %d　指纹 %s　本局结束（%s）\n各家最终：%s" % [
			int(g.seed_value), str(g.fingerprint()), _hm_street(g), "　".join(counts)]
	else:
		status.text = "种子 %d　指纹 %s　阶段 %s\n%s\n各家：%s" % [
			int(g.seed_value), str(g.fingerprint()), _hm_street(g), line2, "　".join(counts)]
	# 公共牌：5 个位置，没翻的显示 ??
	var shown := int(g.board_count())
	for i in range(5):
		if i < shown:
			board_flow.add_child(_hm_chip(sevens_name(int(g.board[i])), 52, false))
		else:
			board_flow.add_child(_hm_chip("??", 52, true))
	# 我的手牌：2 张（用 my_hand_text 的等价信息：牌面 + 能凑出的牌型）
	var hc = g.hole.get(hme)
	var mine := 0
	if hc is Array and hme != "":
		for c3 in hc:
			hand_flow.add_child(_hm_chip(sevens_name(int(c3)), 52, false))
			mine += 1
	if mine == 0:
		hand_flow.add_child(_hm_chip("—", 52, true))
	var hn := ""
	if mine > 0 and int(g.board_count()) >= 3:
		hn = "　→ %s" % str(g.hand_name_of(hme))
	hand_lab.text = "我的手牌：%s" % hn
	# 动作行：作用于当前行动者
	var can_act := cur != ""
	var owe := 0
	var mr := 0
	if can_act:
		owe = int(g.call_owe(cur))
		mr = int(g.min_raise_to())
	if can_act:
		act_lab.text = "当前行动：%s" % cur
		if cur == hme:
			act_lab.text += "　（就是你，本轮由你录入）"
	else:
		act_lab.text = "当前行动：（没有人在行动 —— 点「结算并入账」或重开新局）"
	b_fold.disabled = not can_act
	b_check.disabled = not (can_act and bool(g.can_check(cur)))
	b_call.disabled = not (can_act and owe > 0)
	b_raise.disabled = not (can_act and bool(g.can_raise(cur)))
	b_fold.text = "弃牌"
	b_check.text = "过牌"
	b_call.text = ("跟注(欠 %d)" % owe) if owe > 0 else "跟注（不欠）"
	b_raise.text = ("加注到(≥%d)" % mr) if can_act else "加注到"
	if can_act:
		var t := raise_edit.text.strip_edges()
		if t == "" or int(float(t)) < mr:
			raise_edit.text = str(mr)   # 预填最小加注额，点「加注到」就是最小加注
	# 提示行：最近一条动作 / 拒绝原因 + 内核记录尾巴
	var tail := ""
	var ll = g.log_lines
	if ll is Array and (ll as Array).size() > 0:
		tail = "　｜　内核记录：%s" % str((ll as Array)[(ll as Array).size() - 1])
	msg_lab.text = hm_msg + tail
	# 摊牌 / 结束：每人的牌型名 + 输赢（压成一行，纵向空间留给手牌与按钮）
	if bool(g.finished):
		var rate := _hm_int(rate_edit.text, 100)
		if rate < 1:
			rate = 1
		var dl: Dictionary = g.points_deltas(rate)
		var parts := []
		for nm3 in g.order:
			var p3 := str(nm3)
			var r = g.result_of(p3)
			var hn2 := str(r.get("hand_name", "?"))
			if bool(r.get("folded", false)):
				hn2 = "已弃牌"
			var wt := "输"
			if bool(g.who_won(p3)):
				wt = "赢"
			var sg := "+"
			if int(dl.get(p3, 0)) < 0:
				sg = ""
			parts.append("%s %s %s%s%d分" % [p3, hn2, wt, sg, int(dl.get(p3, 0))])
		var win_names := []
		var wl = g.winners_list()
		if wl is Array:
			for w4 in wl:
				win_names.append(str(w4))
		var settled_note := ""
		if hm_settled:
			settled_note = "（本局已入账）"
		win_lab.text = "摊牌：%s　｜　赢家 %s；点「结算并入账」按 %d 筹码 = 1 分%s" % [
			"　".join(parts), "、".join(win_names), rate, settled_note]
	else:
		win_lab.text = ""