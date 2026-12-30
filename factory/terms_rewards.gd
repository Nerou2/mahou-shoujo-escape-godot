extends Control

const Style := preload("res://factory/interface_finish.gd")
const Night := preload("res://factory/night_ui.gd")
const Loot := preload("res://factory_loot.gd")
const Terms := preload("res://factory/terms.gd")
const Grades := [Style.QualityInk[2], Style.QualityInk[3]]
const Line := Color("#364362")
const Danger := Color("#ffa58e")
const TableTop := [168, 412]

var total := 0
var capped := false
var score: Label
var next_step: Label
var flash: Tween
var gains: Array[Label] = []
var rates: Array[Label] = []

func _label(caption: String, area: Rect2, points: int, color: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Style.label(caption,points,color)
	add_child(label)
	label.position = area.position
	label.size = area.size
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label

func _ready() -> void:
	score = _label("",Rect2(18,24,116,58),42,Style.Paper,HORIZONTAL_ALIGNMENT_CENTER)
	_label("危险值",Rect2(18,78,116,28),17,Danger,HORIZONTAL_ALIGNMENT_CENTER)
	next_step = _label("",Rect2(182,125,158,32),17,Style.Print,HORIZONTAL_ALIGNMENT_RIGHT)
	_label("理论加成",Rect2(153,16,196,36),21,Style.Paper)
	for i in 2:
		var y := 57 + i*35
		_label(["罕见","稀有"][i],Rect2(153,y,78,32),18,Grades[i])
		gains.append(_label("",Rect2(230,y,110,32),22,Grades[i],HORIZONTAL_ALIGNMENT_RIGHT))
	for table in 2:
		var y: int = TableTop[table]
		_label(["资料与录像带","其他随机物品"][table],Rect2(40,y,290,34),22,Style.Paper)
		_label("箱级",Rect2(24,y+40,80,32),17,Style.Quiet)
		for i in 3:
			_label(["普通","罕见","稀有"][i],Rect2(77+89*i,y+40,86,32),17,Style.Print if i==0 else Grades[i-1],HORIZONTAL_ALIGNMENT_RIGHT)
		for tier in 3:
			var top := y+77+43*tier
			_label("%d 级"%(tier+1),Rect2(24,top,80,38),19,Style.Print)
			for i in 3:
				rates.append(_label("",Rect2(77+89*i,top,86,38),19,Style.Print if i==0 else Grades[i-1],HORIZONTAL_ALIGNMENT_RIGHT))

func refresh(selection: Dictionary, lucky: bool, alert: int, hardcore: bool) -> void:
	var raw := Terms.points(selection)+Terms.alert_points(alert)
	var previous := total
	total = Terms.effective(raw,hardcore)
	score.text = str(total)
	var extra := Terms.bonus(total)
	next_step.text = tr("下一阶  %d") % (total-total%Terms.STEP+Terms.STEP)
	for i in 2:
		gains[i].text = "+%.1f%%" % (extra[i]*.01)
	if extra.y>Terms.bonus(previous).y:
		if flash: flash.kill()
		flash = create_tween()
		flash.tween_property(score,"modulate",Color.WHITE,.32).from(Danger)
	capped = true
	for table in 2:
		for tier in 3:
			var odds := Loot.rates(tier+1,lucky,alert if table==0 else 0,hardcore,raw)
			if odds!=Vector2i(3000,5000): capped=false
			var values := [10000-odds.x-odds.y,odds.x,odds.y]
			for i in 3:
				rates[table*9+tier*3+i].text = "%.1f%%" % (values[i]*.01)
	if capped: next_step.text = "掉率已达上限"
	queue_redraw()

func _draw() -> void:
	draw_style_box(Style.box(Color("#161f37"),Line,0,0,9),Rect2(Vector2.ZERO,size))
	Night.wash(self,Rect2(2,6,size.x-4,144),Color("#bf699f1c"),Color("#bf699f00"),true)
	var center := Vector2(76,66)
	draw_circle(center,50,Color("#111729"))
	var ink := Danger if total>0 else Style.Quiet
	draw_arc(center,55,PI*.75,PI*2.25,64,ink,3,true)
	Style.spark(self,center+Vector2(0,52),8,ink)
	for i in Terms.STEP:
		draw_rect(Rect2(24+34*i,139,29,5),Danger if capped or i<total%Terms.STEP else Line)
	Night.wash(self,Rect2(1,161,size.x-2,1),Night.Rim,Color(Night.Rim,.18))
	for y in TableTop:
		Style.spark(self,Vector2(24,y+18),8,Night.Gold)
		for i in 3:
			var top: int = y+76+i*43
			if i%2==0: draw_rect(Rect2(12,top,size.x-24,40),Color("#869fe50d"))
			draw_line(Vector2(15,top),Vector2(349,top),Line)
