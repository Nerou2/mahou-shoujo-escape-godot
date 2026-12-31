extends Control

const Style := preload("res://factory/interface_finish.gd")
const Night := preload("res://factory/night_ui.gd")
const Alert := preload("res://factory/alert_rules.gd")
const Portrait := preload("res://factory/portrait_panel.gd")
const Body := Alert.Body
const Binding := Body.Binding
var portrait := Portrait.new()
var rows := VBoxContainer.new()
var title: Label
var flip := Button.new()
var model: Body
var rear := false

func _ready() -> void:
	var panel:=Panel.new()
	panel.size=Vector2(266,520)
	panel.add_theme_stylebox_override("panel",Style.box(Color("#202942"),Night.Rim,0,0,9))
	add_child(panel)
	panel.add_child(portrait)
	portrait.position=Vector2(6,4)
	portrait.size=Vector2(254,462)
	flip.size=Vector2(242,44)
	flip.position=Vector2(12,466)
	panel.add_child(flip)
	Night.action(flip)
	flip.pressed.connect(func():
		rear=not rear
		_face())
	title=Style.label("",23,Night.Gold,true)
	title.position=Vector2(290,3)
	title.size=Vector2(610,44)
	add_child(title)
	var scroll:=preload("res://factory/touch_scroll.gd").new()
	scroll.position=Vector2(286,56)
	scroll.size=Vector2(628,464)
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	rows.size_flags_horizontal=SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation",5)
	scroll.add_child(rows)

func _exit_tree() -> void:
	if model: model.free()

func _face() -> void:
	portrait.show_facing(model,&"",Portrait.Facing.BACK if rear else Portrait.Facing.FRONT)
	flip.text="看背面" if portrait.figure.visible else "看正面"
	flip.visible = not portrait.fixed_outfit
	flip.disabled=portrait.active_back_slot(model)==&""

func present(rules: Alert, selection: Dictionary, run_seed: int) -> void:
	if model: model.free()
	model=Body.new()
	model.primary_family=Binding.Family.ROPE if run_seed&1 else Binding.Family.LEATHER
	rules.opening(model,selection,run_seed)
	portrait.show_equipment(model)
	_face()
	title.text=tr("初始装备　·　%s")%(tr("绳索") if run_seed&1 else tr("皮革"))
	for row in rows.get_children():
		rows.remove_child(row)
		row.queue_free()
	var names:={}
	for region in Body.REGIONS:
		for group in region.groups:
			for part in group.parts:
				for leaf in (part[2] if part.size()>2 else [part]): names[leaf[0]]=leaf[1]
	var displayed:={}
	for slot in model._worn:
		var item:=model.binding_at(slot)
		if displayed.has(item): continue
		displayed[item]=true
		var row:=Panel.new()
		row.custom_minimum_size.y=46
		row.add_theme_stylebox_override("panel",Style.box(Color("#1c2940"),Color("#354365"),0,0,5))
		rows.add_child(row)
		var locked:=item.has_lock
		var grade:=item.level
		_text(row,16,128,names.get(slot,"配件"),Style.Quiet)
		_text(row,148,305,item.display_name,Style.Paper)
		if grade: _text(row,458,56,tr("%d 级")%grade,Night.Gold)
		if item.trait_of("lockable"):
			var state: String=["未上锁","前锁","后锁","双锁"][item.suit_locks] if item.kind==Binding.Kind.LATEX_SUIT else ("已上锁" if locked else "未上锁")
			_text(row,526,78,state,Color("#ffad98") if locked else Color("#95dfcd"))

func _text(row: Control,x: int,width: int,caption: String,tint: Color) -> void:
	var label:=Style.label(caption,18,tint)
	row.add_child(label)
	label.position=Vector2(x,0)
	label.size=Vector2(width,46)
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	if label.get_minimum_size().x>=width: label.tooltip_text=caption
