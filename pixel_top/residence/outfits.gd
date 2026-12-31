extends ColorRect

signal closed
const Bindings := preload("res://factory/key_bindings.gd")
const Options := preload("res://factory/display_options.gd")
const Style := preload("res://factory/interface_finish.gd")
const Wood := preload("res://pixel_top/residence/cabinet_style.gd")
const Portrait := preload("res://factory/art/hero_unbound.png")
const Casual := preload("res://pixel_top/residence/casual.png")
const CASUAL := 3
const Skins := Options.Skins
const Profile := preload("res://player/escape_progress.gd")
const Iron := preload("res://factory/iron_art.gd")
const DefaultHome := 6
const DefaultIron := 7
const Hat := 10
const Suit := 11
const Labels := {0:"黑丝连体衣",1:"白丝连体衣",DefaultHome:"沿用局内底衣",DefaultIron:"原版",Suit:"蓝色",Suit+1:"黑色"}
const Keys := [&"",&"",Skins.NUDE_TONE,Skins.CASUAL,Skins.SWIM,Skins.OFFICE,&"",&"",Skins.IRON,Skins.DEFECT,Skins.HAT,&"",&""]
var profile: Profile
const Groups := [[DefaultHome,CASUAL,4,5],[0,1,2],[DefaultIron,8,9],[Hat],[Suit,Suit+1]]
const Categories := ["常服","底衣","铁男","饰品","全身拘束衣 Ⅰ"]
const Viewer := preload("res://factory/skin_viewer.gd")
const Frame := preload("res://factory/skin_card.gd")
var groups: Array = [[CASUAL,4,5]] if Options.healthy else Groups
var choices: Array[Button] = []
var preview := Sprite2D.new()
var notice := Label.new()
var tabs: Array[Button] = []
var filters: Array[Button] = []
var group := 0
var current := DefaultHome
var framed := Control.new()
var switch_art: Button
var title: Label
var enlarge: Button
var zoom_button: Button
var card := false

static func selected() -> int:
	if Options.healthy: return Keys.find(Options.health_skin)
	return Keys.find(Options.home_skin) if Options.home_skin else Options.fabric_style

func _ready() -> void:
	if not profile: profile = Profile.new()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	color = Wood.Shade
	theme = Style.make_theme(preload("res://factory/art/fonts/body.otf"),22)
	var panel := Panel.new()
	preload("res://factory/modal_fit.gd").center(self,panel,Vector2(1140,760))
	Wood.frame(panel,510,118,634)
	preview.position = Vector2(255,334)
	preview.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	panel.add_child(preview)
	framed.position = Vector2(37,40)
	framed.size = Vector2(436,595)
	framed.mouse_filter = MOUSE_FILTER_IGNORE
	framed.draw.connect(func(): Frame.paint(framed,preview.texture,Rect2(Vector2.ZERO,framed.size)))
	panel.add_child(framed)
	enlarge = _button(panel,Rect2(8,12,491,650),"",_view)
	enlarge.flat = true
	for key in ["normal","hover","pressed","focus"]: enlarge.add_theme_stylebox_override(key,StyleBoxEmpty.new())
	enlarge.focus_mode = FOCUS_NONE
	enlarge.tooltip_text = "点击放大"
	enlarge.accessibility_name = "放大立绘"
	switch_art = _button(panel,Rect2(62,677,184,54),"查看穿戴",_switch_art)
	zoom_button = _button(panel,Rect2(264,677,184,54),"放大观赏",_view)
	var heading := Style.label("衣柜",Bindings.fit_key(Style.Display,tr("衣柜"),144,38),Wood.Ink,true)
	heading.position = Vector2(551,41)
	panel.add_child(heading)
	for i in (0 if Options.healthy else 2):
		var tab := _button(panel,Rect2(713+i*195,37,184,59),["常服","局内使用"][i],_section.bind(i==1))
		tabs.append(tab)
	for i in groups.size()-1:
		var b := _button(panel,Rect2(551+i*120,144,110 if i<3 else 185,51),Categories[i+1],_group.bind(i+1))
		b.add_theme_font_size_override("font_size",Bindings.fit_key(b.get_theme_font("font"),tr(b.text),b.size.x-16,19))
		filters.append(b)
	title = Style.label("",24,Wood.Ink,true)
	title.position = Vector2(551,145)
	panel.add_child(title)
	title.draw.connect(func():
		title.draw_line(Vector2(76,18),Vector2(524,18),Wood.Muted,5,true)
		title.draw_line(Vector2(76,17),Vector2(524,17),Wood.Gold,2,true)
		for x in [76,524]:
			title.draw_circle(Vector2(x,18),7,Wood.Brass,true,-1,true)
			title.draw_circle(Vector2(x,17),4,Wood.Gold,true,-1,true)
	)
	choices.resize(Keys.size())
	for items in groups:
		for row in items.size():
			var i: int = items[row]
			var words: String = Skins.LIST[Keys[i]].name if Keys[i] else Labels[i]
			var option := _button(panel,Rect2(550+(row%2)*281,214+floori(row*.5)*202,263,185),words,_select.bind(i))
			for key in ["normal","hover","pressed","disabled"]:
				option.get_theme_stylebox(key).content_margin_top = 146
			option.toggle_mode = true
			option.add_theme_font_size_override("font_size",Bindings.fit_key(option.get_theme_font("font"),tr(words),247,20))
			option.draw.connect(_badge.bind(option,i))
			choices[i] = option
	notice.position = Vector2(552,656)
	notice.size = Vector2(354,65)
	notice.add_theme_color_override("font_color",Wood.Ink)
	notice.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	notice.add_theme_font_size_override("font_size",19)
	panel.add_child(notice)
	_button(panel,Rect2(935,662,159,60),"返回",_close)
	_section(false)
	Style.reveal(panel)

func _button(parent: Control, area: Rect2, words: String, action: Callable) -> Button:
	var b := Button.new()
	b.position = area.position
	b.size = area.size
	b.text = words
	Wood.button(b,words=="返回")
	parent.add_child(b)
	b.pressed.connect(action)
	return b

func _locked(i: int) -> bool:
	if Options.healthy: return not Options.health_available(profile.archive,Keys[i])
	return Keys[i] != &"" and not Skins.owns(profile.archive,Keys[i])

func _worn() -> int:
	match group:
		0: return selected() if Options.healthy or Options.home_skin else DefaultHome
		1: return Options.fabric_style
		2: return Keys.find(Options.iron_skin) if Options.iron_skin else DefaultIron
		3: return Hat if profile.wears_santa_hat else -1
		_: return Suit+int(Options.suit_black)

func _thumbnail(i: int) -> Texture2D:
	if Options.healthy: return load(Skins.LIST[Keys[i]].pose)
	if Keys[i]: return load(Skins.LIST[Keys[i]].card)
	if i==DefaultIron:
		var icon := AtlasTexture.new()
		icon.atlas = Iron.Atlas
		icon.region = Rect2(0,0,Iron.Tile,Iron.Tile)
		return icon
	if i>=Suit:
		return load("res://factory/art/hero_latex_suit_black.png" if i>Suit else "res://factory/art/hero_latex_suit.png")
	if i==DefaultHome: return Options.fabric(Portrait.resource_path)
	return Portrait if i==0 else load(Options.PEARL_DIR+"hero_unbound.png")

func _badge(b: Button, i: int) -> void:
	var locked := _locked(i)
	var worn := i == _worn()
	if not b.has_meta("thumbnail"): b.set_meta("thumbnail",_thumbnail(i))
	var art: Texture2D = b.get_meta("thumbnail")
	var bounds := Rect2(8,8,247,135)
	b.draw_style_box(Style.box(Color("#f4dfce"),Wood.Edge,0,0,6),bounds)
	var dim := art.get_size()
	var pic := bounds.grow(-2)
	if i in [DefaultIron,Hat]:
		var side := pic.size.y
		b.draw_texture_rect(art,Rect2(pic.get_center()-Vector2.ONE*side*.5,Vector2.ONE*side),false)
	else:
		var width := minf(dim.x,dim.y*pic.size.aspect())
		if i==DefaultHome: width *= .56
		var height := width/pic.size.aspect()
		var top := clampf(dim.y*.18-height*.5,0,dim.y-height) if Keys[i] or i==DefaultHome else height*.38
		b.draw_texture_rect_region(art,pic,Rect2((dim.x-width)*.5,top,width,height))
	if locked or worn:
		var at := Vector2(231,31)
		b.draw_circle(at,17,Wood.Muted if locked else Wood.Active,true,-1,true)
		if locked:
			b.draw_arc(at+Vector2(0,-2),5,PI,TAU,20,Wood.Cream,2,true)
			b.draw_rect(Rect2(at-Vector2(7,2),Vector2(14,11)),Wood.Cream,true)
		else:
			b.draw_polyline(PackedVector2Array([at+Vector2(-8,0),at+Vector2(-2,6),at+Vector2(8,-6)]),Wood.Cream,3,true)

func _section(in_game: bool) -> void:
	_group(1 if in_game else 0)

func _highlight(button: Button, active: bool) -> void:
	button.toggle_mode = true
	button.set_pressed_no_signal(active)

func _group(index: int) -> void:
	if index >= groups.size(): return
	group = index
	for i in tabs.size(): _highlight(tabs[i],i==int(group>0))
	for i in filters.size():
		filters[i].visible = group>0
		_highlight(filters[i],i+1==group)
	title.visible = group==0
	title.text = "常服" if Options.healthy else "自宅"
	if not group and choices[DefaultHome] and choices[DefaultHome].has_meta("thumbnail"): choices[DefaultHome].remove_meta("thumbnail")
	for i in choices.size():
		if choices[i]: choices[i].visible = i in groups[group]
	_refresh(_worn() if _worn() >= 0 else Hat)
	choices[current].grab_focus()

func _select(i: int) -> void:
	if not i in groups[group]: return
	var saved := true
	if not _locked(i):
		match group:
			0: saved = Options.store_option("portrait","health_skin" if Options.healthy else "home_skin",Keys[i])
			1: saved = Options.store_option("portrait","pearl",Options.FABRIC_VALUES[i])
			2: saved = Options.store_option("portrait","iron_skin",Keys[i])
			3: saved = profile.toggle_santa_hat()
			4: saved = Options.store_option("portrait","suit_black",i == Suit+1)
	_refresh(i)
	if not saved: notice.text = "换装保存失败"

func _refresh(i: int) -> void:
	current = i
	for index in groups[group]:
		var b := choices[index]
		b.set_pressed_no_signal(index == i)
		b.queue_redraw()
	notice.text = "未解锁 · 在皮肤池抽取" if _locked(i) else (("点击摘下" if profile.wears_santa_hat else "已摘下") if i==Hat else "")
	card = not Options.healthy and i in [CASUAL,4,5,8,9]
	switch_art.visible = card
	zoom_button.position.x = 264 if card else 163
	_display()

func _switch_art() -> void:
	if Options.healthy: return
	card = not card
	_display()

func _display() -> void:
	var i := current
	switch_art.text = "查看穿戴" if card else "查看立绘"
	if card or i==Hat or i==Options.Fabric.SKIN:
		preview.texture = load(Skins.LIST[Keys[i]].card)
	elif i >= CASUAL and i < DefaultHome:
		preview.texture = load(Skins.LIST[Keys[i]].pose)
	elif i >= DefaultIron and i < Hat:
		var icon := AtlasTexture.new()
		icon.atlas = [Iron.Atlas,Iron.Girl,Iron.Triad][i-DefaultIron]
		icon.region = Rect2(0,0,Iron.Tile,Iron.Tile)
		preview.texture = icon
	elif i >= Suit:
		preview.texture = Options.fabric("res://factory/art/hero_latex_suit.png")
	else:
		preview.texture = Options.fabric(Portrait.resource_path)
	framed.visible = card
	preview.texture_filter = TEXTURE_FILTER_NEAREST if preview.texture is AtlasTexture else TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	preview.visible = not card
	if card: framed.queue_redraw()
	var fit := Vector2(432,595)/preview.texture.get_size()
	preview.scale = Vector2.ONE*minf(fit.x,fit.y)

func _view() -> void:
	Viewer.new().present(self,preview.texture)

func _input(event: InputEvent) -> void:
	if has_node("SkinViewer"): return
	if event.is_action_pressed("ui_cancel") or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed):
		get_viewport().set_input_as_handled()
		_close()

func _close() -> void:
	closed.emit()
	queue_free()
