extends Control

const Style := preload("res://factory/interface_finish.gd")
const Night := preload("res://factory/night_ui.gd")
const Loot := preload("res://factory_loot.gd")
const Terms := preload("res://factory/terms.gd")
const Grades := [Style.QualityInk[2], Style.QualityInk[3]]
const Line := Color("#364362")
const Danger := Color("#ffa58e")
const TableTop := [168, 412]

var total := 0.0
var capped := false
var score: Label
var next_step: Label
var flash: Tween
var quality: Label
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
	_label("掉率档位",Rect2(153,22,92,36),19,Style.Paper)
	quality = _label("",Rect2(244,22,96,36),22,Night.Gold,HORIZONTAL_ALIGNMENT_RIGHT)
	next_step = _label("",Rect2(153,100,187,36),17,Style.Print,HORIZONTAL_ALIGNMENT_RIGHT)
	for table in 2:
		var y: int = TableTop[table]
		_label(["资料与录像带","其他随机物品"][table],Rect2(40,y,290,34),22,Style.Paper)
		_label("箱级",Rect2(24,y+40,80,32),17,Style.Quiet)
		for i in 3:
			_label(["普通","罕见","稀有"][i],Rect2(77+89*i,y+40,86,32),15,Style.Print if i==0 else Grades[i-1],HORIZONTAL_ALIGNMENT_RIGHT)
		for tier in 3:
			var top := y+77+43*tier
			_label(tr("%d 级")%(tier+1),Rect2(24,top,80,38),19,Style.Print)
			for i in 3:
				rates.append(_label("",Rect2(77+89*i,top,86,38),19,Style.Print if i==0 else Grades[i-1],HORIZONTAL_ALIGNMENT_RIGHT))

func refresh(selection: Dictionary, lucky: bool, alert: int, hardcore: bool, former := false) -> void:
	var raw := Terms.points(selection,former)+Terms.alert_points(alert)
	var previous := total
	total = Terms.effective(raw,hardcore)
	score.text = Terms.score_text(total)
	score.add_theme_font_size_override("font_size",34 if score.text.length()>4 else 42)
	var level := Terms.quality_step(total)
	capped = level == Terms.MAX_QUALITY
	quality.text = "%d / %d" % [level,Terms.MAX_QUALITY]
	next_step.text = tr("已达最高档") if capped else tr("下一档  %d") % ((level+1)*Terms.STEP)
	if level > Terms.quality_step(previous):
		if flash: flash.kill()
		flash = create_tween()
		flash.tween_property(score,"modulate",Color.WHITE,.32).from(Danger)
	for table in 2:
		for tier in 3:
			var odds := Loot.rates(tier+1,lucky,alert if table==0 else 0,hardcore,raw)
			var values := [10000-odds.x-odds.y,odds.x,odds.y]
			for i in 3:
				var pattern := "%.1f%%" if values[i]%10==0 else "%.2f%%"
				rates[table*9+tier*3+i].text = pattern % (values[i]*.01)
	queue_redraw()

func _draw() -> void:
	draw_style_box(Style.box(Color("#161f37"),Line,0,0,9),Rect2(Vector2.ZERO,size))
	Night.wash(self,Rect2(2,6,size.x-4,144),Color("#bf699f1c"),Color("#bf699f00"),true)
	var center := Vector2(76,66)
	draw_circle(center,50,Color("#111729"))
	var ink := Danger if total>0 else Style.Quiet
	draw_arc(center,55,PI*.75,PI*2.25,64,ink,3,true)
	Style.spark(self,center+Vector2(0,52),8,ink)
	var width := 188.0 / Terms.MAX_QUALITY
	var level := Terms.quality_step(total)
	for i in Terms.MAX_QUALITY:
		draw_rect(Rect2(153+width*i,74,width-2,8),Night.Gold if i<level else Line)
	Night.wash(self,Rect2(1,161,size.x-2,1),Night.Rim,Color(Night.Rim,.18))
	for y in TableTop:
		Style.spark(self,Vector2(24,y+18),8,Night.Gold)
		for i in 3:
			var top: int = y+76+i*43
			if i%2==0: draw_rect(Rect2(12,top,size.x-24,40),Color("#869fe50d"))
			draw_line(Vector2(15,top),Vector2(349,top),Line)
