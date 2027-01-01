extends Control

signal closed
signal packed(keys: Array)

const Profile := preload("res://player/escape_progress.gd")
const Pool := Profile.Pool
const Skills := Profile.Skills
const Loot := preload("res://factory_loot.gd")
const Catalog := preload("res://items/catalog.gd")
const Night := preload("res://factory/night_ui.gd")
const Style := preload("res://factory/interface_finish.gd")
const Stage := preload("res://factory/star_stage.gd")
const Device := preload("res://factory/input_device.gd")
const Skins := Pool.Skins
const SkinCard := preload("res://factory/skin_card.gd")
const Showcase := preload("res://factory/skin_showcase.gd")
var cover_buttons := {}
var cover_title: Label
var cover_category: Label
var cover_count: Label
var cover_art: Button
var cover_texture: Texture2D
var cover_motion: Tween
var skin_pool := false
var cover_id := Skins.CASUAL
const ProjectorArt := preload("res://factory/art/star_tools.svg")
const ToolFrames := {&"saw":Vector2(0,0), &"scissors":Vector2(1,0), &"wire":Vector2(0,1), &"oil_pack":Vector2(1,1)}
const Body := preload("res://factory/art/fonts/body.otf")
const Ink := Color("#12152b")
const Gold := Color("#ffe09e")
const Fog := Color("#bdc7e8")
const White := Color("#fff9ed")
const Line := Color("#595e89")
const Dark := Color("#151b38ed")
const Purple := Color("#c9a7ff")
const Tabs := ["仓库","星轨抽取","录像带兑换"]
enum View { DEPOT, BANNER, EXCHANGE, ODDS, HISTORY, REVEAL, RESULT, PACK, UNKNOWN, SKIN_UP }

var profile := Profile.new()
var view := View.DEPOT
var stage := Stage.new()
var page := Control.new()
var selection := []
var capacity := Profile.Inventory.pocket_capacity(0)
var results := []
var group := 2
var voucher := true
var selected: StringName
var tape_cards := {}
var tape_title: Label
var tape_effect: Label
var tape_confirm: Button
var tape_affordable := false
var log_indices: Array[int] = []
var log_page := 0
var log_prev: Button
var log_next: Button
var log_number: Label
var log_rows: Control
var notice: Label
var sheet: Control
var wallet: Label
var shown_coins := -1
var sending := false

const TileSize := Vector2(244,164)
const StockRows := 3
var cards := {}
var filters: Array[Button] = []
var pockets := []
var undo_stack: Array[Array] = []
var proposed := ""
var inventory_title: Label
var pack_title: Label
var hint: Label
var launch: Button
var undo: Button
var clear: Button
var stock_grid: GridContainer
var total_stock := 0
var stock_page := 0
var flight: Tween
var token: TextureRect
var unknown_card: Button
var unknown_keys: Array[String] = []
var unknown_skills: Array[String] = []
var unknown_return := View.DEPOT

static func prepare(parent: Control, build, cancel: Callable, confirm: Callable, keys = null) -> bool:
	# Restart launches directly after packing. Setup edits a draft even with empty stock.
	if keys == null and build.progress.archive.stock.is_empty(): return false
	var menu := new()
	menu.capacity = Profile.Inventory.pocket_capacity(build.points.z)
	menu.view = View.PACK
	menu.closed.connect(cancel)
	if keys != null: menu.selection = keys.duplicate()
	menu.packed.connect(confirm)
	parent.add_child(menu)
	if keys == null: menu.launch.text = "确认出发"
	return true

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = Style.make_theme(Body,21)
	add_child(stage)
	stage.finished.connect(_open.bind(View.RESULT))
	add_child(page)
	page.size = Stage.Center*2
	resized.connect(_center)
	_center()
	_open(view)

func _process(_delta: float) -> void:
	profile.check_balance()
	if wallet and shown_coins != profile.archive.coins: _refresh_wallet()

func _refresh_wallet() -> void:
	shown_coins = profile.archive.coins
	var amount := str(shown_coins)
	wallet.add_theme_font_size_override("font_size",25 if amount.length() <= 4 else 21)
	wallet.text = tr("魔法币  ") + amount

func _exit_tree() -> void:
	profile.check_balance()

func _center() -> void:
	page.position = ((size-page.size)*.5).round()

func _input(event: InputEvent) -> void:
	if has_node("SkinViewer"): return
	if not is_visible_in_tree() or sending: return
	if view in [View.DEPOT,View.PACK]:
		if event is InputEventKey and event.pressed and not event.echo and event.is_command_or_control_pressed() and event.keycode == KEY_Z and view == View.PACK:
			get_viewport().set_input_as_handled()
			_undo_pack()
			return
		if event.is_action_pressed("ui_page_down") or event.is_action_pressed("ui_page_up"):
			get_viewport().set_input_as_handled()
			_page_stock(1 if event.is_action_pressed("ui_page_down") else -1)
			return
	if view==View.HISTORY:
		var wheel: bool = event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP]
		if wheel or event.is_action_pressed("ui_page_down") or event.is_action_pressed("ui_page_up"):
			get_viewport().set_input_as_handled()
			_turn_history(1 if event.is_action_pressed("ui_page_down") or (wheel and event.button_index==MOUSE_BUTTON_WHEEL_DOWN) else -1)
			return
	var secondary: bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed
	if event.is_action_pressed(&"ui_cancel") or secondary:
		get_viewport().set_input_as_handled()
		_back()

func _back() -> void:
	if view == View.UNKNOWN:
		_open(unknown_return)
		return
	if view == View.PACK and proposed:
		_cancel_swap()
		return
	if view == View.REVEAL:
		stage.end()
	elif view in [View.RESULT,View.HISTORY,View.ODDS,View.SKIN_UP]:
		_open(View.BANNER)
	else:
		sending = true
		closed.emit()
		queue_free()

func _label(parent: Control, area: Rect2, words: String, points := 21, tone := White, title := false, align := HORIZONTAL_ALIGNMENT_LEFT, wrap := false) -> Label:
	var text := tr(words)
	if not wrap and text and not text.contains("\n"):
		points = Stage.fitted_size(Style.Display if title else Body,text,points,area.size.x)
	var label := Style.label(words,points,tone,title)
	if wrap: label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.position = area.position
	label.size = area.size
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.horizontal_alignment = align
	label.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label

func _btn(parent: Control, area: Rect2, words: String, action: Callable, hot := false, points := 22) -> Button:
	var b := Button.new()
	b.text = words
	b.position = area.position
	b.size = area.size
	Night.action(b,hot,5)
	if words: points = Stage.fitted_size(Body,tr(words),points,area.size.x-16)
	b.add_theme_font_size_override("font_size",points)
	Device.bind_menu_accept(b)
	parent.add_child(b)
	b.pressed.connect(action)
	return b

func _panel(area: Rect2) -> Panel:
	var p := Panel.new()
	p.position = area.position
	p.size = area.size
	p.add_theme_stylebox_override("panel",Style.box(Color("#11172fe8"),Line,0,0,9))
	p.draw.connect(func():
		Night.wash(p,Rect2(2,6,p.size.x-4,minf(110,p.size.y-9)),Color("#766aef1a"),Color("#766aef00"),true)
		Night.line(p,Vector2(19,1),Vector2(p.size.x*.64,1),Night.Violet)
	)
	sheet.add_child(p)
	return p

func _grid(area: Rect2, columns: int) -> GridContainer:
	var scroll := preload("res://factory/touch_scroll.gd").new()
	scroll.position = area.position
	scroll.size = area.size
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	sheet.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation",15)
	grid.add_theme_constant_override("v_separation",15)
	scroll.add_child(grid)
	return grid

func _open(next: int) -> void:
	if sending: return
	cards.clear()
	tape_cards.clear()
	selected = &""
	filters.clear()
	pockets.clear()
	unknown_card = null
	view = next
	if view in [View.DEPOT,View.EXCHANGE]: skin_pool = false
	stage.banner = view == View.BANNER and not skin_pool
	stage.showcase = view == View.BANNER and skin_pool
	cover_buttons.clear()
	cover_texture = null
	wallet = null
	if sheet:
		page.remove_child(sheet)
		sheet.queue_free()
	sheet = Control.new()
	page.add_child(sheet)
	sheet.size = page.size
	if view == View.REVEAL:
		_btn(sheet,Rect2(1230,42,140,56),"跳过  ›",stage.end).grab_focus()
		return
	sheet.draw.connect(func():
		Night.line(sheet,Vector2(64,112),Vector2(1376,112),Night.Gold)
		Night.line(sheet,Vector2(1376,112),Vector2(64,112),Night.Violet)
	)
	if view == View.PACK:
		_label(sheet,Rect2(75,36,560,60),"背包与仓库",35,Gold,true)
	else:
		var first := 0 if view == View.DEPOT else 1
		for i in range(first,Tabs.size()):
			var active := (view==i or (i==View.BANNER and view in [View.ODDS,View.HISTORY,View.REVEAL,View.RESULT]) or (i==View.DEPOT and view==View.UNKNOWN))
			if i == View.BANNER and skin_pool: active = false
			var x := 65+(i-first)*200
			var action := _switch_pool.bind(false) if i == View.BANNER else _open.bind(i)
			var tab := _btn(sheet,Rect2(x+(200 if i>View.BANNER else 0),37,184,56),Tabs[i],action,active)
			if active: tab.grab_focus()
			if i == View.BANNER:
				var empty := Skins.remaining(profile.archive).is_empty()
				var pool_tab := _btn(sheet,Rect2(x+200,37,184,56),"皮肤池 · 已集齐" if empty else "皮肤池",_switch_pool.bind(true),skin_pool)
				pool_tab.disabled = empty
				if skin_pool and not empty: pool_tab.grab_focus()
		wallet = _label(sheet,Rect2(1038,34,176,62),"",21,Gold,false,HORIZONTAL_ALIGNMENT_RIGHT)
		_refresh_wallet()
		wallet.draw.connect(func():
			var points := wallet.get_theme_font_size("font_size")
			var x := wallet.size.x-Body.get_string_size(wallet.text,HORIZONTAL_ALIGNMENT_LEFT,-1,points).x-30
			_coin(wallet,Vector2(x,31),15,Gold)
		)
	_btn(sheet,Rect2(1248,37,127,56),"返回",_back)
	notice = _label(sheet,Rect2(72,845,1296,43),"",20,Color("#ffb4a8"),false,HORIZONTAL_ALIGNMENT_CENTER)
	if not profile.readable: notice.text = "局外存档读取失败"
	match view:
		View.BANNER: _banner()
		View.SKIN_UP: _skin_up_page()
		View.RESULT: _result()
		View.ODDS: _odds()
		View.HISTORY: _history()
		View.EXCHANGE: _exchange()
		View.PACK, View.DEPOT: _depot()
		View.UNKNOWN: _unknown_page()

func _coin(c: Control, at: Vector2, r: float, ink: Color) -> void:
	c.draw_circle(at,r,ink,false,2,true)
	c.draw_arc(at,r-4,.2,TAU-.2,36,ink,1,true)
	Style.spark(c,at,r*.62,ink)

func _switch_pool(skins: bool) -> void:
	if skins and Skins.remaining(profile.archive).is_empty(): return
	skin_pool = skins
	if skins: cover_id = Skins.target(Skins.counters(profile.archive))
	_open(View.BANNER)

func _banner() -> void:
	if skin_pool:
		_skin_banner()
		return
	_label(sheet,Rect2(95,216,490,40),"录 像 带　／　钥 匙 卡",20,Gold)
	var nameplate := _label(sheet,Rect2(84,247,560,136),"星轨回响",98,White,true)
	nameplate.add_theme_color_override("font_shadow_color",Color("#9278e4a8"))
	nameplate.add_theme_constant_override("shadow_offset_y",5)
	sheet.draw.connect(func():
		for i in 5: _star(sheet,Vector2(114+i*42,413),16,Gold)
		sheet.draw_line(Vector2(322,413),Vector2(523,413),Gold,1.2,true)
		Style.spark(sheet,Vector2(524,413),7,Gold)
	)
	_label(sheet,Rect2(94,449,570,62),"稀有录像带自选",41,Gold,true)
	_label(sheet,Rect2(96,519,510,48),"每 10 抽至少 1 件四星及以上奖品",23,Fog)
	_btn(sheet,Rect2(96,600,166,53),"概率详情",_open.bind(View.ODDS),false,20)
	_btn(sheet,Rect2(279,600,166,53),"抽取记录",_open.bind(View.HISTORY),false,20)
	_draw_controls()

func _enlarge(parent: Control, area: Rect2, art: Texture2D) -> void:
	var button := Button.new()
	button.flat = true
	button.position = area.position
	button.size = area.size
	button.tooltip_text = "放大立绘"
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(func(): preload("res://factory/skin_viewer.gd").new().present(self,art))
	parent.add_child(button)

func _skin_up_button(area: Rect2) -> void:
	var pool := Skins.counters(profile.archive)
	var active := Skins.target(pool) != &""
	_btn(sheet,area,"更换 UP" if active else "自选 UP",_open.bind(View.SKIN_UP),true)

func _skin_up_page() -> void:
	var pool := Skins.counters(profile.archive)
	var target := Skins.target(pool)
	var remaining := Skins.remaining(profile.archive)
	var hint := "抽到五星时，所选款概率为 50%。没抽中，下次五星必得。"
	if remaining.size()==1: hint = "仅剩一款，下次五星必得。"
	elif pool.get("up_due",false): hint = "下次五星必得所选款，更换目标保留保底。"
	_label(sheet,Rect2(81,143,225,68),"自选 UP",38,Gold,true)
	_label(sheet,Rect2(301,147,858,60),hint,23,White)
	if target != &"":
		_btn(sheet,Rect2(1178,149,174,56),"取消 UP",_choose_skin_up.bind(&""))
	var grid := _grid(Rect2(80,235,1290,608),4)
	var focus: Button
	for id: StringName in remaining:
		var on := id == target
		var entry: Dictionary = Skins.LIST[id]
		var b := _btn(grid,Rect2(0,0,307,284),"",_choose_skin_up.bind(id),on)
		b.custom_minimum_size = b.size
		b.accessibility_name = tr(entry.name)
		b.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var art: Texture2D = load(entry.card)
		b.draw.connect(SkinCard.paint.bind(b,art,Rect2(24,22,259,174)))
		_label(b,Rect2(8,205,291,44),entry.name,25,Ink if on else White,true,HORIZONTAL_ALIGNMENT_CENTER)
		_label(b,Rect2(8,246,291,28),"当前 UP" if on else _skin_category(id),18,Ink if on else Fog,false,HORIZONTAL_ALIGNMENT_CENTER)
		if on or not focus: focus = b
	if focus: focus.grab_focus()

func _choose_skin_up(id: StringName) -> void:
	if not profile.select_skin_up(id):
		notice.text = "UP 选择未保存"
		return
	_switch_pool(true)

func _skin_banner() -> void:
	var remaining := Skins.remaining(profile.archive)
	if remaining.is_empty():
		_switch_pool(false)
		return
	# Only the gallery is filtered. Pity, draw eligibility and stock use the full pool.
	var ids := remaining.filter(func(id): return id not in [Skins.HAT,Skins.NUDE_TONE])
	sheet.draw.connect(func():
		Showcase.backdrop(sheet,ids.size()>1)
		for i in 5:
			var at := Vector2(123+i*40,337)
			_star(sheet,at,17,Gold)
			_star(sheet,at-Vector2(1,2),11,Showcase.Ivory)
	)
	cover_title = _label(sheet,Rect2(97,186,558,116),"",90,White,true)
	cover_title.add_theme_color_override("font_shadow_color",Color("#563d97a8"))
	cover_title.add_theme_constant_override("shadow_offset_y",4)
	cover_category = _label(sheet,Rect2(334,309,340,55),"",27,Gold,true)
	_label(sheet,Rect2(103,425,165,52),"星衣典藏" if ids else "可抽取",28,White,true)
	_label(sheet,Rect2(282,428,140,48),tr("剩余 %d 款") % remaining.size(),21,Fog)
	_label(sheet,Rect2(430,428,214,48),"五星不重复",22,Gold,false,HORIZONTAL_ALIGNMENT_RIGHT)
	_btn(sheet,Rect2(102,637,175,55),"卡池说明",_open.bind(View.ODDS))
	_btn(sheet,Rect2(294,637,175,55),"抽取记录",_open.bind(View.HISTORY))
	_skin_up_button(Rect2(486,637,162,55))
	if ids.is_empty():
		cover_id = &""
		cover_title.text = "星衣典藏"
		cover_category.text = "局内使用"
		var names := remaining.map(func(id): return tr(Skins.LIST[id].name))
		_label(sheet,Rect2(105,496,540,86),"　·　".join(names),32,White,true)
		var back := Control.new()
		back.position = Showcase.Plate.position
		back.size = Showcase.Plate.size
		back.mouse_filter = MOUSE_FILTER_IGNORE
		back.draw.connect(Showcase.paint.bind(back,null))
		sheet.add_child(back)
		_draw_controls()
		return
	var pitch := mini(110,floori(548.0/ids.size()))
	for i in ids.size():
		var id: StringName = ids[i]
		var tex: Texture2D = load(Skins.LIST[id].card)
		var b := _btn(sheet,Rect2(107+i*pitch,492,pitch-15,113),"",_cover.bind(id))
		b.toggle_mode = true
		b.flat = true
		b.accessibility_name = tr(Skins.LIST[id].name)
		b.tooltip_text = b.accessibility_name
		b.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		b.draw.connect(Showcase.thumbnail.bind(b,tex))
		cover_buttons[id] = b
	cover_art = _btn(sheet,Showcase.Plate,"",_view_cover)
	cover_art.flat = true
	cover_art.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	cover_art.accessibility_name = "放大立绘"
	cover_art.tooltip_text = "放大立绘"
	cover_art.pivot_offset = cover_art.size*.5
	cover_art.draw.connect(func(): Showcase.paint(cover_art,cover_texture))
	if ids.size() > 1:
		for step in [-1,1]:
			var b := _btn(sheet,Rect2(986+step*324,384,72,72),"",func(): _cover(ids[posmod(ids.find(cover_id)+step,ids.size())]))
			b.accessibility_name = "上一款" if step<0 else "下一款"
			b.flat = true
			b.draw.connect(Showcase.arrow.bind(b,step))
	cover_count = _label(sheet,Rect2(965,696,114,40),"",19,Gold,false,HORIZONTAL_ALIGNMENT_CENTER)
	cover_count.visible = ids.size()>1
	_cover(cover_id if cover_id in ids else ids[0])
	_draw_controls()

func _view_cover() -> void:
	preload("res://factory/skin_viewer.gd").new().present(self,cover_texture)

func _cover(id: StringName) -> void:
	if not cover_buttons.has(id): return
	cover_id = id
	var entry: Dictionary = Skins.LIST[id]
	cover_texture = load(entry.card)
	cover_title.text = tr(entry.name)
	cover_title.add_theme_font_size_override("font_size",Stage.fitted_size(Style.Display,cover_title.text,90,550))
	cover_category.text = _skin_category(id)
	cover_category.add_theme_font_size_override("font_size",Stage.fitted_size(Style.Display,cover_category.text,27,340))
	cover_count.text = "%02d   /   %02d" % [cover_buttons.keys().find(id)+1,cover_buttons.size()]
	for key in cover_buttons:
		cover_buttons[key].set_pressed_no_signal(key==id)
	cover_art.queue_redraw()
	if cover_motion: cover_motion.kill()
	cover_art.rotation = -.034
	cover_art.scale = Vector2.ONE*.95
	cover_motion = cover_art.create_tween().set_parallel().set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	cover_motion.tween_property(cover_art,"rotation",0.,.4)
	cover_motion.tween_property(cover_art,"scale",Vector2.ONE,.34)

func _skin_category(id: StringName) -> String:
	match Skins.LIST[id].slot:
		"home": return tr("常服") if Skins.healthy else tr("常服 · 自宅")
		"iron": return tr("局内使用 · 铁男")
		_: return tr("局内使用 · 主角")

func _draw_controls() -> void:
	if skin_pool and Skins.remaining(profile.archive).is_empty():
		_label(sheet,Rect2(94,755,890,64),tr("皮肤已集齐　·　本次 %d 抽，消耗 %d 枚魔法币") % [results.size(),results.size()],26,Gold,true)
		_btn(sheet,Rect2(1016,755,333,69),"返回星轨抽取",_switch_pool.bind(false),true).grab_focus()
		return
	var a := Skins.counters(profile.archive) if skin_pool else profile.archive
	var boutique := skin_pool and view==View.BANNER
	var up := Skins.target(a) if skin_pool else &""
	var show_up: bool = skin_pool and (up != &"" or a.get("up_due",false))
	var track := _panel(Rect2(66,739,1308,101))
	track.draw.connect(func():
		var y := 71 if skin_pool and not show_up else 88
		for i in 9:
			var fill := clampf((a.five-i*10)/10.0,0,1)
			var x := 36+i*58
			track.draw_rect(Rect2(x,y,54,4),Line)
			if fill: track.draw_rect(Rect2(x,y,54*fill,4),Gold)
		Style.spark(track,Vector2(36+a.five*5.8,y+2),6,Gold)
	)
	_label(sheet,Rect2(101,754 if skin_pool and not show_up else 747,520,44),tr("距五星至多   %d   抽") % (90-a.five),25,Gold)
	if show_up:
		var status := tr("已保留 UP 保底，请选择目标")
		if up != &"":
			var guaranteed: bool = a.get("up_due",false) or Skins.remaining(profile.archive).size()==1
			status = tr("下次五星必得「%s」" if guaranteed else "五星 UP　%s　50%%") % tr(Skins.LIST[up].name)
		_label(sheet,Rect2(102,784,520,39),status,20,White)
	if not skin_pool and (a.choice_due or a.radiance==3):
		_label(sheet,Rect2(102,784,520,39),"下次五星必得自选",19,Fog)
	for count in [1,10]:
		var b := _btn(sheet,Rect2(663 if count==1 else 1016,755,333,69),"",_pull.bind(count),count==10)
		b.accessibility_name = "单抽" if count==1 else "十连"
		if boutique:
			b.flat = true
			b.draw.connect(Showcase.ticket.bind(b,count==10))
		var ink := Ink if count==10 else White
		_label(b,Rect2(41,0,118,69),b.accessibility_name,29,ink,true)
		_label(b,Rect2(228,0,85,69),"× %d" % count,24,ink)
		b.draw.connect(func():
			b.draw_line(Vector2(163,16),Vector2(163,53),Color(ink,.27))
			_coin(b,Vector2(199,35),15,ink)
		)

func _pull(count: int) -> void:
	if view not in [View.RESULT,View.BANNER]: return
	if skin_pool and Skins.remaining(profile.archive).is_empty(): return
	profile.check_balance()
	if profile.archive.coins < count:
		notice.text = "魔法币不足"
		return
	var prizes := profile.draw_prizes(count,skin_pool)
	if prizes.is_empty():
		notice.text = "抽取未保存，魔法币未扣除"
		return
	_reveal(prizes)

func _reveal(prizes: Array) -> void:
	results = prizes
	_open(View.REVEAL)
	stage.play(results.map(_award))

# Presentation copies never enter reward history or the saved profile.
func _award(prize: Dictionary) -> Dictionary:
	var icon: Texture2D
	var label: String
	var category := "稀 有 录 像 带"
	if prize.id in Skins.LIST:
		var entry: Dictionary = Skins.LIST[prize.id]
		return {"stars":5,"icon":load(entry.card),"label":tr(entry.name),"category":_skin_category(prize.id),"skin":true,"card":false}
	if prize.id in Pool.CHOICE_GROUPS:
		if prize.id == Pool.COMMON_CHOICE:
			icon = Catalog.Tapes[0]
			category = "普 通 录 像 带"
		else:
			icon = Stage.Tape
		label = "自选券"
	elif Skills.NAMES.has(prize.id):
		icon = Catalog.Tapes[Skills.group(prize.id)]
		label = Skills.NAMES[prize.id]
	else:
		var item := Catalog.supply(prize.id)
		if item == null:
			return {"stars":prize.stars, "icon":preload("res://factory/art/warehouse.svg"), "label":tr("未知内容"), "category":tr("其 他 版 本 内 容"), "card":false}
		if ToolFrames.has(prize.id):
			var art := AtlasTexture.new()
			art.atlas = ProjectorArt
			art.filter_clip = true
			var cell := ProjectorArt.get_size()*.5
			art.region = Rect2(ToolFrames[prize.id]*cell,cell)
			icon = art
		else:
			icon = item.icon
		label = item.display_name
		if prize.id in Pool.CARDS: category = "房 间 钥 匙 卡"
	return {"stars":prize.stars, "icon":icon, "label":tr(label), "category":tr(category), "card":prize.id in Pool.CARDS}

func _star(c: Control, at: Vector2, r: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		pts.append(at+Vector2.from_angle(-PI*.5+TAU*i/10)*r*(1 if i%2==0 else .48))
	c.draw_colored_polygon(pts,color)

func _name(prize: Dictionary) -> String:
	if prize.id in Skins.LIST: return tr(Skins.LIST[prize.id].name)
	if prize.id in Pool.CHOICE_GROUPS: return tr("%s录像带自选") % tr(Loot.Item.RARITY_NAMES[Pool.CHOICE_GROUPS[prize.id]+1])
	if Skills.NAMES.has(prize.id): return Skills.NAMES[prize.id]
	var item := Catalog.supply(prize.id)
	return item.display_name if item else tr("未知内容（%s）") % String(prize.id)

func _icon(c: Control, tex: Texture2D, area: Rect2) -> TextureRect:
	var pic := TextureRect.new()
	pic.texture = tex
	pic.texture_filter = TEXTURE_FILTER_LINEAR
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = MOUSE_FILTER_IGNORE
	pic.position = area.position
	pic.size = area.size
	c.add_child(pic)
	return pic

func _card(prize: Dictionary, index: int) -> void:
	var one := results.size()==1
	var w := 352 if one else 239
	var h := 423 if one else 234
	var x := 544 if one else 91+(index%5)*255
	var y := 234 if one else 195+floori(index/5.0)*250
	var p := _panel(Rect2(x,y,w,h))
	p.pivot_offset = p.size*.5
	var tone: Color = Stage.Tints[prize.stars-3]
	p.add_theme_stylebox_override("panel",Style.box(Ink.lerp(tone,.13),tone,0,0,8))
	p.draw.connect(func():
		p.draw_texture_rect(stage.halo,Rect2(0,0,w,h*.77),false,Color(tone,.44))
		var cx := w*.5
		for i in prize.stars:
			_star(p,Vector2(cx+(i-(prize.stars-1)*.5)*24,h*(.65 if one else .61)),10,tone)
		for side in [-1,1]:
			for i in 7:
				var corner := Vector2(cx+side*(cx-10)-2,h*(.10+i*.07))
				p.draw_rect(Rect2(corner,Vector2(4,7)),Color(tone,.36))
			p.draw_line(Vector2(cx+side*12,6),Vector2(cx+side*(cx-12),6),Color(tone,.42))
		Style.spark(p,Vector2(cx,7),8,tone)
		p.draw_line(Vector2(14,h-3),Vector2(w-14,h-3),tone,4)
	)
	var desc := "已入库"
	if prize.id in Pool.CHOICE_GROUPS:
		desc = "自选券 ×1"
	elif Skills.NAMES.has(prize.id):
		var tier := Skills.group(prize.id)
		var grade := tr(Loot.Item.RARITY_NAMES[tier+1])
		desc = tr("%s映片 +%d") % [grade,1] if prize.converted else tr("%s录像带 +1") % grade
	if prize.id in Skins.LIST:
		desc = tr("已解锁 · 衣柜")
		var art: Texture2D = stage.awards[index].icon
		p.draw.connect(func(): SkinCard.paint(p,art,Rect2(w*.12,17,w*.76,h*.52-17)))
		_enlarge(p,Rect2(0,0,w,h),art)
	else:
		_icon(p,stage.awards[index].icon,Rect2(w*.14,h*.11,w*.72,h*.39))
	_label(p,Rect2(0,h*.686,w,h*.13),_name(prize),32 if one else 23,tone,true,HORIZONTAL_ALIGNMENT_CENTER)
	_label(p,Rect2(0,h*.826,w,h*.112),desc,22 if one else 17,Fog,false,HORIZONTAL_ALIGNMENT_CENTER)
	p.modulate.a = 0
	var tween := p.create_tween()
	tween.tween_interval(.048*index)
	tween.tween_property(p,"modulate:a",1,.19)
	tween.parallel().tween_property(p,"scale",Vector2.ONE,.33).from(Vector2(.07,1.07)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(p,"position:y",float(y),.27).from(y+31.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	if prize.stars>=4:
		var foil := Control.new()
		p.add_child(foil)
		foil.size = Vector2(w,h)
		foil.clip_contents = true
		foil.mouse_filter = MOUSE_FILTER_IGNORE
		var shine := Control.new()
		shine.mouse_filter = MOUSE_FILTER_IGNORE
		foil.add_child(shine)
		shine.draw.connect(func():
			for gap in [0,57]:
				var left := float(gap)
				var end := left+(38 if gap==0 else 8)
				shine.draw_colored_polygon(PackedVector2Array([Vector2(left,0),Vector2(end,0),Vector2(end-91,h),Vector2(left-91,h)]),Color(tone.lerp(Color.WHITE,.71),.20 if prize.stars==5 else .115))
			Style.spark(shine,Vector2(0,9),11,tone)
		)
		shine.position.x = -70
		var sweep := shine.create_tween().set_loops(0 if prize.stars==5 else 1)
		sweep.tween_interval(.54+index*.05)
		sweep.tween_property(shine,"position:x",w+105.,.86).from(-70.)
		sweep.tween_interval(2.0)

func _result() -> void:
	_label(sheet,Rect2(90,124,500,58),"抽取结果",32,White,true)
	if skin_pool and not Skins.remaining(profile.archive).is_empty():
		_skin_up_button(Rect2(613,126,186,53))
	for i in results.size(): _card(results[i],i)
	if profile.archive.common_vouchers:
		_btn(sheet,Rect2(817,126,255,53),tr("普通自选  × %d") % profile.archive.common_vouchers,_pick_group.bind(0,true),true)
	if profile.archive.vouchers:
		_btn(sheet,Rect2(1090,126,255,53),tr("稀有自选  × %d") % profile.archive.vouchers,_pick_group.bind(2,true),true)
	_draw_controls()

func _odds() -> void:
	_panel(Rect2(72,152,1296,669))
	_label(sheet,Rect2(118,181,248,62),"卡池说明" if skin_pool else "抽取规则",36,White,true)
	_label(sheet,Rect2(379,181,642,62),"第 74 抽起，五星概率依次为 6.6%、12.6%、18.6%…第 90 抽必出。",21,Gold)
	var four_pity := tr("第 9 抽四星概率升至 56.1%，第 10 抽保底。")
	if not skin_pool and profile.archive.tape_due:
		four_pity += tr(" 下次四星保底，罕见录像带和普通自选券各 50%。")
	var rows := [
		[Gold,"五星　0.6%","稀有录像带自选基础概率 50%。未抽中自选，下次五星必得自选。","未中自选时，随机稀有录像带占 50%，档案室、监控室钥匙卡各占 25%。"],
		[Purple,"四星　5.1%","罕见消耗品 80%，罕见录像带和普通录像带自选券各 10%。",four_pity],
		[Stage.Tints[0],"三星　94.3%","普通消耗品 ×1。","同类奖品等概率抽取。单抽和十连共用保底。五星优先，四星顺延。"]]
	if skin_pool:
		rows[0] = [Gold,"五星　0.6%","选定 UP 后，抽到五星时有 50% 概率获得所选款。未抽中则下次五星必得。","未选 UP 时，所有未解锁的皮肤等概率出现。抽中所选款后自动取消 UP。"]
	for i in rows.size():
		var y := 266+i*116
		var r: Array = rows[i]
		_label(sheet,Rect2(121,y,252,52),r[1],26,r[0],true)
		_label(sheet,Rect2(379,y,948,50),r[2],21)
		_label(sheet,Rect2(379,y+42,948,66),r[3],19,Fog,false,HORIZONTAL_ALIGNMENT_LEFT,true)
	if skin_pool:
		_label(sheet,Rect2(122,634,1120,50),"皮肤池独立保底",24,Gold,true)
		_label(sheet,Rect2(122,729,1190,50),"更换或取消 UP 会保留保底。重新选定后生效。",21,Fog)
		_label(sheet,Rect2(122,680,1190,50),"集齐所有皮肤后暂时关闭。十连中途集齐会立即停抽，只扣实际抽数的魔法币。",21)
		return
	_label(sheet,Rect2(122,634,1120,50),"星辉保护（仅五星）",24,Gold,true)
	_label(sheet,Rect2(122,680,1190,50),"初始 1 层。未中自选加 1 层，抽中自选减 1 层，最低 0 层。保底自选不改变层数。",21)
	_label(sheet,Rect2(122,729,1190,50),"未中自选时，2 层有 10% 概率改为自选，3 层必定改为自选。触发后回到 1 层。",21,Fog)
	_label(sheet,Rect2(1030,180,274,62),tr("星辉   %d 层") % profile.archive.radiance,22,Gold,false,HORIZONTAL_ALIGNMENT_RIGHT)

func _arrive(node: Control, delay := 0.0) -> void:
	node.modulate.a = 0
	var end := node.position
	node.position.y += 9
	var tween := node.create_tween().set_parallel()
	tween.tween_property(node,"position",end,.18).set_delay(delay).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(node,"modulate:a",1.0,.14).set_delay(delay)

func _history() -> void:
	var records: Array = profile.archive.history
	var totals := [records.size(),0,0,0]
	for prize in records: totals[prize.stars-2] += 1
	_label(sheet,Rect2(80,143,430,58),tr("最近 %d 抽") % records.size() if records else "抽取记录",31,Gold,true)
	for i in 4:
		var caption := tr("全部") if i==0 else tr("%d 星") % (i+2)
		var tab := _btn(sheet,Rect2(573+i*201,144,187,55),"%s   %d" % [caption,totals[i]],_filter_history.bind(i))
		filters.append(tab)
	log_prev = _btn(sheet,Rect2(470,775,153,58),"上一页",_turn_history.bind(-1))
	log_next = _btn(sheet,Rect2(817,775,153,58),"下一页",_turn_history.bind(1))
	log_number = _label(sheet,Rect2(623,775,194,58),"",23,White,false,HORIZONTAL_ALIGNMENT_CENTER)
	log_rows = Control.new()
	log_rows.position = Vector2(80,226)
	sheet.add_child(log_rows)
	_filter_history(0)

func _filter_history(index: int) -> void:
	log_indices.clear()
	var records: Array = profile.archive.history
	for i in range(records.size()-1,-1,-1):
		if not index or records[i].stars==index+2: log_indices.append(i)
	for i in filters.size():
		filters[i].modulate = Color.WHITE if i==index else Color("#abb3cb")
		filters[i].add_theme_color_override("font_color",Gold if i==index else Fog)
		filters[i].add_theme_stylebox_override("normal",Style.box(Color("#413955") if i==index else Dark,Gold if i==index else Line,5,5,6))
	filters[index].grab_focus()
	log_page = 0
	_show_history()

func _turn_history(step: int) -> void:
	var next := log_page+step
	if next < 0 or next*10 >= log_indices.size(): return
	log_page = next
	var owner := get_viewport().gui_get_focus_owner()
	_show_history()
	if owner==log_next and log_next.disabled: log_prev.grab_focus()
	elif owner==log_prev and log_prev.disabled: log_next.grab_focus()

func _show_history() -> void:
	for child in log_rows.get_children():
		log_rows.remove_child(child)
		child.queue_free()
	var pages := ceili(log_indices.size()/10.0)
	log_prev.disabled = log_page==0
	log_next.disabled = log_page+1>=pages
	log_number.text = "%d  /  %d" % [log_page+1,pages] if pages else "—"
	if not pages:
		_label(log_rows,Rect2(0,170,1280,130),"暂无记录",26,Fog,false,HORIZONTAL_ALIGNMENT_CENTER)
		return
	var a := profile.archive
	for j in mini(10,log_indices.size()-10*log_page):
		var index := log_indices[10*log_page+j]
		var prize: Dictionary = a.history[index]
		var tone: Color = Stage.Tints[prize.stars-3]
		var row := Panel.new()
		row.position = Vector2((j%2)*650,floori(j*.5)*106)
		row.size = Vector2(630,94)
		row.add_theme_stylebox_override("panel",Style.box(Dark,Color(tone,.4),0,0,7))
		log_rows.add_child(row)
		row.draw.connect(func():
			Night.wash(row,Rect2(2,2,277,90),Color(tone,.16),Color(tone,0))
			for n in prize.stars: _star(row,Vector2(117+n*21,68),8,tone)
		)
		var title := tr("皮肤")
		if prize.id not in Skins.LIST or Skins.available(prize.id):
			_icon(row,_award(prize).icon,Rect2(16,12,72,70))
			title = tr("%s录像带") % tr(_name(prize)) if Skills.NAMES.has(prize.id) else _name(prize)
		_label(row,Rect2(109,9,340,42),title,23,tone,true)
		_label(row,Rect2(451,9,154,42),"#%d" % (a.draws+Skins.counters(a).draws-a.history.size()+index+1),19,Fog,false,HORIZONTAL_ALIGNMENT_RIGHT)
		if prize.get("skin_pool",false): _label(row,Rect2(242,48,110,36),"皮肤池",17,Fog)
		if prize.get("converted",false): _label(row,Rect2(363,48,242,36),"映片 +1",19,tone,false,HORIZONTAL_ALIGNMENT_RIGHT)
		_arrive(row,.018*floori(j*.5))

func _pick_group(tier: int, use_ticket := false) -> void:
	group = tier
	voucher = use_ticket
	_open(View.EXCHANGE)

func _exchange() -> void:
	var a := profile.archive
	var grade := tr(Loot.Item.RARITY_NAMES[group+1])
	var due := 1 if voucher else 2
	var balance: int = a[Pool.VOUCHER_KEYS[group]] if voucher else a.shards[group]
	_label(sheet,Rect2(86,142,610,68),tr("%s录像带") % grade,36,Gold,true)
	_label(sheet,Rect2(690,145,658,64),"满级录像带每盘换 1 枚同品质映片",21,Fog,false,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in 5:
		var ticket := i < 2
		var index: int = [2,0,2,1,0][i]
		var active := voucher == ticket and group == index
		var amount: int = a[Pool.VOUCHER_KEYS[index]] if ticket else a.shards[index]
		var caption := (tr("%s自选券" if ticket else "%s映片") % tr(Loot.Item.RARITY_NAMES[index+1])) + "  × %d" % amount
		var tab := _btn(sheet,Rect2(82+i*258,228,244,63),caption,_pick_group.bind(index,ticket),active)
		if active: tab.grab_focus()
	var ids: Array = Skills.RARE if group == 2 else Skills.GROUPS[group]
	var compact := ids.size() > 8
	var columns := 3 if ids.size() == 9 else 4
	var step := Vector2(430 if columns == 3 else 322,110 if compact else 157)
	for i in ids.size():
		var id: StringName = ids[i]
		var rank := profile.skill_level(id)
		var count: int = profile.tapes.get(id,0)
		var at := Vector2(83,308 if compact else 319) + Vector2(i%columns, floori(float(i)/columns)) * step
		var b := _btn(sheet,Rect2(at,step-Vector2(15,12 if compact else 14)),"",_select_tape.bind(id))
		tape_cards[id] = b
		b.disabled = rank==3
		b.accessibility_name = Skills.NAMES[id]
		_icon(b,Catalog.Tapes[group],Rect2(14,6,70,70) if compact else Rect2(14,15,81,80))
		_label(b,Rect2(105,1 if compact else 14,197,43),Skills.NAMES[id],23,White,true)
		_label(b,Rect2(105,38 if compact else 61,197,39),tr("%d 级　%s") % [rank,tr(Skills.progress(count,id))],19,Fog)
		if rank==3: b.modulate.a = .59
		b.draw.connect(func():
			var active := selected==id
			if active:
				b.draw_rect(Rect2(Vector2(2,2),b.size-Vector2(4,4)),Gold,false,2)
				Style.spark(b,Vector2(b.size.x-22,22),8,Gold)
			var goals := Skills.thresholds(id)
			var start: int = goals[rank-1] if rank else 0
			var slots: int = goals[rank]-start if rank<3 else 1
			var width := (b.size.x-40.0)/slots
			for n in slots:
				var filled := rank==3 or n<count-start
				var tone := Style.Mint if filled else (Gold if active and n==count-start else Line)
				b.draw_rect(Rect2(22+n*width,b.size.y-(18 if compact else 28),width-4,7),tone)
		)
	_panel(Rect2(82,648,1276,185))
	_label(sheet,Rect2(110,661,906,49),(tr("%s自选券" if voucher else "%s映片") % grade) + " ×%d" % due,21,Fog)
	tape_title = _label(sheet,Rect2(110,710,928,49),"选择录像带",26,Gold,true)
	tape_effect = _label(sheet,Rect2(110,762,932,59),"",19,White)
	tape_effect.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tape_confirm = _btn(sheet,Rect2(1076,711,256,70),"确认兑换",_redeem,true)
	tape_confirm.disabled = true
	tape_affordable = balance >= due
	if balance < due: notice.text = tr("还差 %d 张%s自选券" if voucher else "还差 %d 枚%s映片") % [due-balance,grade]

func _select_tape(id: StringName) -> void:
	if selected: tape_cards[selected].queue_redraw()
	selected = id
	var b: Button = tape_cards[id]
	b.queue_redraw()
	b.grab_focus()
	var count: int = profile.tapes.get(id,0)
	var rank := profile.skill_level(id)
	var left: int = Skills.thresholds(id)[rank]-count-1
	var outcome := tr("升至 %d 级") % (rank+1) if not left else tr("兑换后还差 %d 盘") % left
	tape_title.text = "%s   ×1      %s" % [tr(Skills.NAMES[id]),outcome]
	tape_effect.text = tr("%d 级") % (rank+1) + "   " + Skills.description(id,rank+1)
	tape_confirm.disabled = not tape_affordable

func _redeem() -> void:
	if not selected or not tape_affordable: return
	var id := selected
	if not profile.choose(id,voucher):
		notice.text = "兑换未保存，请重试"
		return
	_open(View.EXCHANGE)
	notice.add_theme_color_override("font_color",Style.Mint)
	notice.text = tr("%s录像带 +1") % tr(Skills.NAMES[id])
	var card: Button = tape_cards[id]
	if not card.disabled: card.grab_focus()
	_arrive(notice)
	card.create_tween().tween_property(card,"self_modulate",Color.WHITE,.38).from(Color(1.8,1.6,1.2))

func _depot() -> void:
	var packing := view == View.PACK
	var stock: Dictionary = profile.archive.stock
	total_stock = 0
	unknown_keys.clear()
	var keys: Array = []
	for key in stock:
		if Profile.is_known_stock_key(key):
			total_stock += stock[key]
			keys.append(key)
		elif key is String:
			unknown_keys.append(key)
	unknown_skills.clear()
	for id in profile.tapes:
		if (id is StringName or id is String) and not Skills.NAMES.has(StringName(String(id))):
			var amount = profile.tapes[id]
			if amount is int and amount > 0: unknown_skills.append(String(id))
	inventory_title = _label(sheet,Rect2(83,143,300,68),tr("库存　%d 件") % total_stock,31,Gold,true)
	_panel(Rect2(78,233,816,583))
	stock_grid = _grid(Rect2(100,253,787,545),3)
	var groups := ["全部","道具","钥匙","钥匙卡"]
	for i in groups.size():
		var tab := _btn(sheet,Rect2(360+i*135,148,125,56),groups[i],_filter_stock.bind(i),false,20)
		tab.toggle_mode = true
		tab.add_theme_color_override("font_pressed_color",Gold)
		tab.disabled = true
		filters.append(tab)
	keys.sort_custom(func(a: String,b: String):
		var id := a.get_slice("/",0)
		var other := b.get_slice("/",0)
		if id == other: return a.get_slice("/",1).to_int() < b.get_slice("/",1).to_int()
		return id < other
	)
	for key in keys:
		var item := Loot.stocked(key)
		if not item: continue
		var category := 3 if Pool.is_card_key(key) else (2 if item.category() == item.Category.KEY else 1)
		filters[category].disabled = false
		filters[0].disabled = false
		var card: Control
		if packing:
			card = _btn(stock_grid,Rect2(),"",_toggle_item.bind(key,-1))
		else:
			card = Panel.new()
			card.add_theme_stylebox_override("panel",Style.box(Style.QualityBase[item.rarity],Style.QualityEdge[item.rarity],0,0,8))
			stock_grid.add_child(card)
		card.custom_minimum_size = TileSize
		var ink: Color = Style.QualityInk[item.rarity]
		_icon(card,item.icon,Rect2(16,16,110,78))
		var count := _label(card,Rect2(121,11,104,44),"× %d" % stock[key],23,ink,false,HORIZONTAL_ALIGNMENT_RIGHT)
		if item.maximum_uses>1:
			_label(card,Rect2(121,52,104,34),item.wear_label(),18,Fog,false,HORIZONTAL_ALIGNMENT_RIGHT)
		_label(card,Rect2(16,99,225,49),item.display_name,22,ink,true)
		cards[key] = {"item":item,"button":card,"count":count,"category":category}
		card.tooltip_text = item.inspection_note
		card.draw.connect(_draw_stock.bind(key))
	if not unknown_keys.is_empty() or not unknown_skills.is_empty():
		_unknown_card()
		filters[0].disabled = false
	_filter_stock(stock_page if not filters[stock_page].disabled else 0)
	if stock.is_empty():
		var depot := Control.new()
		depot.position = Vector2(486,420)
		depot.mouse_filter = MOUSE_FILTER_IGNORE
		sheet.add_child(depot)
		depot.draw.connect(func():
			Night.orbit(depot,Vector2.ZERO,69,Night.Violet)
			depot.draw_texture_rect(preload("res://factory/art/warehouse.svg"),Rect2(-45,-45,90,90),false)
		)
		_label(sheet,Rect2(102,506,766,54),"仓库为空",30,White,true,HORIZONTAL_ALIGNMENT_CENTER)
	_panel(Rect2(922,233,443,583))
	if packing:
		pack_title = _label(sheet,Rect2(954,248,380,59),"",29,White,true)
		undo = _btn(sheet,Rect2(1150,254,88,48),"撤销",_undo_pack,false,18)
		undo.tooltip_text = tr("撤销　Ctrl+Z")
		clear = _btn(sheet,Rect2(1245,254,86,48),"清空",_clear_pack,false,18)
		hint = _label(sheet,Rect2(955,310,385,60),"",18,Fog)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var step := mini(105,floori(324.0/capacity))
		var half := (step-11)*.5
		for i in capacity:
			var slot := _btn(sheet,Rect2(955,376+i*step,377,half*2),"",_toggle_item.bind("",i))
			var icon := _icon(slot,null,Rect2(16,half-32,78,64))
			var title := _label(slot,Rect2(110,0,250,half),"",22,White)
			var wear := _label(slot,Rect2(110,half,250,half),"",19,Fog)
			pockets.append({"button":slot,"icon":icon,"title":title,"wear":wear})
			slot.draw.connect(_draw_pocket.bind(i))
		launch = _btn(sheet,Rect2(955,703,377,73),"确认携带",_send,true,26)
		token = TextureRect.new()
		token.mouse_filter = MOUSE_FILTER_IGNORE
		token.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		token.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		token.size = Vector2(60,60)
		sheet.add_child(token)
		_refresh_pack([])
		for key in cards: _refresh_card(key)
		launch.grab_focus()
	else:
		_label(sheet,Rect2(959,258,388,70),"空间背包",32,Gold,true)
		var counts := [0,5,10].map(Profile.Inventory.pocket_capacity)
		_label(sheet,Rect2(959,331,369,80),tr("法力　0／5／10\n可带　%d／%d／%d 件") % counts,22,White)
		if stock.keys().any(Pool.is_card_key):
			_label(sheet,Rect2(959,414,388,43),"钥匙卡每种限带 1 张，本局可反复刷卡",19,Fog)
		_label(sheet,Rect2(959,466,380,55),"满级资料兑换",26,White,true)
		for i in 3:
			_icon(sheet,Catalog.Papers[i],Rect2(960+i*126,544,75,61))
			var rate := _label(sheet,Rect2(990+i*126,607,75,41),str(Pool.RATES[i]),20,Style.QualityInk[i+1])
			rate.draw.connect(_coin.bind(rate,Vector2(-18,21),10,Gold))
		_btn(sheet,Rect2(960,703,365,73),"星轨抽取",_open.bind(View.BANNER),true,26)

func _unknown_count() -> int:
	var total := 0
	for key in unknown_keys:
		var count = profile.archive.stock.get(key,0)
		if count is int: total += count
	return total

func _unknown_card() -> void:
	var count := _unknown_count()
	var card := _btn(stock_grid,Rect2(),"",_open_unknown,false,20)
	card.custom_minimum_size = TileSize
	_icon(card,preload("res://factory/art/warehouse.svg"),Rect2(16,16,110,78))
	var top := ("× %d" % count) if count > 0 else (tr("技能 %d 种") % unknown_skills.size())
	_label(card,Rect2(121,11,104,44),top,23 if count > 0 else 19,Fog,false,HORIZONTAL_ALIGNMENT_RIGHT)
	if count > 0 and not unknown_skills.is_empty():
		_label(card,Rect2(121,52,104,34),tr("技能 %d 种") % unknown_skills.size(),18,Fog,false,HORIZONTAL_ALIGNMENT_RIGHT)
	_label(card,Rect2(16,99,225,49),"未知物品包",22,Fog,true)
	card.tooltip_text = "查看未识别的物品和技能"
	var summary := tr("%d 件") % count
	if not unknown_skills.is_empty(): summary += tr("、技能 %d 种") % unknown_skills.size()
	card.accessibility_name = tr("未知物品包　") + summary
	unknown_card = card

func _open_unknown() -> void:
	unknown_return = view
	_open(View.UNKNOWN)

func _unknown_page() -> void:
	var stock: Dictionary = profile.archive.stock
	var keys: Array[String] = []
	for key in stock:
		if key is String and not Profile.is_known_stock_key(key):
			keys.append(key)
	keys.sort()
	var skills: Array = []
	for id in profile.tapes:
		if (id is StringName or id is String) and not Skills.NAMES.has(StringName(String(id))):
			var amount = profile.tapes[id]
			if amount is int and amount > 0: skills.append([String(id), amount])
	skills.sort_custom(func(a, b): return a[0] < b[0])
	_label(sheet,Rect2(83,143,640,68),"未知物品包",31,Gold,true)
	_label(sheet,Rect2(700,143,680,68),"当前版本不可用",22,Fog,false,HORIZONTAL_ALIGNMENT_RIGHT)
	_panel(Rect2(78,233,1296,583))
	var scroll := preload("res://factory/touch_scroll.gd").new()
	scroll.position = Vector2(100,253)
	scroll.size = Vector2(1252,545)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sheet.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation",10)
	scroll.add_child(rows)
	for key in keys:
		_unknown_row(rows,key,"× %d" % stock[key])
	if not skills.is_empty():
		_label(rows,Rect2(0,0,1240,40),"未知技能录像带",22,Gold,true)
		for entry in skills:
			_unknown_row(rows,entry[0],tr("× %d 盘") % entry[1])
	notice.text = "存档已保留这些内容，列表显示原始编号。"
	if keys.is_empty() and skills.is_empty():
		_label(sheet,Rect2(102,525,1248,54),"没有未知物品或技能",30,White,true,HORIZONTAL_ALIGNMENT_CENTER)

func _unknown_row(rows: VBoxContainer, id: String, amount: String) -> void:
	var row := Panel.new()
	row.custom_minimum_size = Vector2(0,70)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_stylebox_override("panel",Style.box(Dark,Color(Fog,.4),0,0,7))
	rows.add_child(row)
	_label(row,Rect2(22,0,700,70),id,23,White,true)
	_label(row,Rect2(1010,0,205,70),amount,23,Fog,false,HORIZONTAL_ALIGNMENT_RIGHT)

func _filter_stock(index: int) -> void:
	stock_page = index
	for i in filters.size(): filters[i].set_pressed_no_signal(i == index)
	for entry in cards.values():
		entry.button.visible = index == 0 or entry.category == index
	if unknown_card: unknown_card.visible = index == 0
	var scroll := stock_grid.get_parent() as ScrollContainer
	scroll.scroll_vertical = 0
	Style.reveal(stock_grid)

func _page_stock(direction: int) -> void:
	var scroll := stock_grid.get_parent() as ScrollContainer
	scroll.scroll_vertical += direction * StockRows * (int(TileSize.y)+stock_grid.get_theme_constant("v_separation"))
	if view != View.PACK: return
	var nearest: Button
	var distance := INF
	for entry in cards.values():
		var button: Button = entry.button
		if not button.visible or button.disabled: continue
		var d := absf(button.position.y-scroll.scroll_vertical)
		if d < distance:
			nearest = button
			distance = d
	if nearest: nearest.grab_focus()

func _draw_stock(key: String) -> void:
	var entry: Dictionary = cards[key]
	var card: Control = entry.button
	var item = entry.item
	if item.maximum_uses > 1:
		var ratio: float = float(item.remaining_uses)/item.maximum_uses
		card.draw_rect(Rect2(144,87,81,4),Style.Edge)
		card.draw_rect(Rect2(144,87,81*ratio,4),Style.Mint if ratio>.3 else Gold)
	var count := selection.count(key)
	if count or key == proposed:
		var tone := Gold if key == proposed else Style.Mint
		card.draw_rect(Rect2(15,154,214,3),tone)
		card.draw_circle(Vector2(20,21),14,Ink)
		if key == proposed:
			_swap_mark(card,Vector2(20,21),tone)
		else:
			card.draw_string(Body,Vector2(6,27),str(count),HORIZONTAL_ALIGNMENT_CENTER,28,17,tone)

func _swap_mark(canvas: Control, center: Vector2, tone: Color) -> void:
	for side in [-1,1]:
		var tip: Vector2 = center + Vector2(8,-3)*side
		canvas.draw_polyline(PackedVector2Array([tip-Vector2(16,0)*side,tip,tip-Vector2(4,4)*side]),tone,2,true)

func _draw_pocket(index: int) -> void:
	var slot: Button = pockets[index].button
	if index >= selection.size():
		var c := slot.size*.5
		for d in [Vector2.RIGHT,Vector2.DOWN]:
			slot.draw_line(c-d*10,c+d*10,Night.Violet,2.0)
	elif proposed and selection[index] != proposed:
		var active := slot.is_hovered() or slot.has_focus()
		slot.draw_rect(Rect2(Vector2.ZERO,slot.size).grow(-4),Gold if active else Color(Gold,.48),false,2)
		if active:
			var y := slot.size.y*.65
			_swap_mark(slot,Vector2(286,y),Gold)
			slot.draw_texture_rect(cards[proposed].item.icon,Rect2(309,y-21,50,42),false)
	else:
		slot.draw_rect(Rect2(6,14,3,slot.size.y-28),Style.Mint)

func _can_add(key: String) -> bool:
	return selection.count(key) < mini(capacity,Pool.pack_limit(profile.archive.stock,key))

func _refresh_card(key: String) -> void:
	var entry: Dictionary = cards[key]
	var card: Button = entry.button
	var left: int = profile.archive.stock[key]-selection.count(key)
	entry.count.text = "× %d" % left
	card.disabled = not _can_add(key)
	card.modulate.a = .58 if card.disabled else 1.0
	card.accessibility_name = "%s　%d" % [tr(entry.item.display_name),left]
	card.queue_redraw()

func _refresh_pack(prior: Array) -> void:
	inventory_title.text = tr("库存　%d 件") % (total_stock-selection.size())
	pack_title.text = tr("背包　%d / %d") % [selection.size(),capacity]
	undo.disabled = undo_stack.is_empty() and proposed.is_empty()
	clear.disabled = selection.is_empty()
	launch.disabled = not proposed.is_empty()
	hint.text = ""
	if proposed:
		hint.text = tr("用「%s」替换哪一件？") % tr(cards[proposed].item.display_name)
	elif selection.any(Pool.is_card_key):
		hint.text = "入场时，每种携带的钥匙卡消耗 1 张"
	if prior != selection:
		for key in prior:
			if not selection.has(key): _refresh_card(key)
		for key in selection: _refresh_card(key)
	for i in pockets.size():
		var slot: Dictionary = pockets[i]
		var filled := i < selection.size()
		slot.button.disabled = not filled
		slot.button.queue_redraw()
		if filled:
			var item = cards[selection[i]].item
			slot.icon.texture = item.icon
			slot.title.text = item.display_name
			slot.title.add_theme_font_size_override("font_size",Stage.fitted_size(Body,tr(item.display_name),22,250))
			slot.wear.text = "本局可反复刷卡" if Pool.is_card_key(selection[i]) else (item.wear_label() if item.maximum_uses>1 else "")
			slot.title.position.y = slot.button.size.y*.25 if not slot.wear.text else 0
			slot.button.accessibility_name = tr("替换" if proposed else "取下") + " · " + tr(item.display_name)
		else:
			slot.icon.texture = null
			slot.title.text = ""
			slot.wear.text = ""
			slot.button.accessibility_name = "空位"

func _cancel_swap() -> void:
	var source: Button = cards[proposed].button
	proposed = ""
	source.queue_redraw()
	_refresh_pack(selection)
	if source.visible: source.grab_focus()
	else: filters[stock_page].grab_focus()

func _undo_pack() -> void:
	if proposed:
		_cancel_swap()
	elif not undo_stack.is_empty():
		_update_selection(undo_stack.pop_back(),false)
		for i in selection.size(): Style.reveal(pockets[i].button)

func _clear_pack() -> void:
	if proposed: _cancel_swap()
	if selection: _update_selection([])

func _update_selection(next: Array, remember := true) -> void:
	if remember:
		undo_stack.append(selection)
		if undo_stack.size() > 32: undo_stack.pop_front()
	var prior := selection
	selection = next
	proposed = ""
	if flight: flight.kill()
	token.hide()
	_refresh_pack(prior)
	if not get_viewport().gui_get_focus_owner():
		if selection: pockets[selection.size()-1].button.grab_focus()
		else: filters[stock_page].grab_focus()

func _fly(key: String, index: int) -> void:
	var card: Control = cards[key].button
	var slot: Button = pockets[index].button
	Style.reveal(slot)
	if not card.visible or not stock_grid.get_parent().get_global_rect().intersects(card.get_global_rect()): return
	token.texture = cards[key].item.icon
	token.position = card.global_position-sheet.global_position+Vector2(41,25)
	token.modulate.a = .88
	token.show()
	flight = token.create_tween().set_parallel()
	flight.tween_property(token,"position",slot.position+Vector2(25,(slot.size.y-token.size.y)*.5),.24).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	flight.tween_property(token,"modulate:a",0.0,.1).set_delay(.14)

func _toggle_item(key: String, slot: int) -> void:
	var next := selection.duplicate()
	if slot >= 0:
		if proposed:
			if selection[slot] == proposed:
				_cancel_swap()
				return
			key = proposed
			next[slot] = key
		else: next.remove_at(slot)
	else:
		if not _can_add(key): return
		if proposed == key:
			_cancel_swap()
			return
		if selection.size() == capacity:
			var old := proposed
			proposed = key
			if old: cards[old].button.queue_redraw()
			cards[key].button.queue_redraw()
			_refresh_pack(selection)
			for i in selection.size():
				if selection[i] != proposed:
					pockets[i].button.grab_focus()
					break
			return
		slot = selection.size()
		next.append(key)
	_update_selection(next)
	if key:
		_fly(key,slot)
		if cards[key].button.disabled: pockets[slot].button.grab_focus()

func _send() -> void:
	if sending or proposed: return
	sending = true
	packed.emit(selection.duplicate())
	queue_free()
