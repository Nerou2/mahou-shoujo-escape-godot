extends Control

const Face := preload("res://factory/command_face.gd")
const Style := Face.Style
const Keys := preload("res://factory/key_bindings.gd")
const PoseNames := ["站立","坐下","仰躺","蹲下"]
const PoseIcons := [&"stand",&"sit",&"lie",&"crouch"]
const MethodNames := ["挣扎","滑脱","解开","切割","润滑","开锁","撬锁"]
var stop := Button.new()
var title := ""
var value := ""
var fraction := -1.0
var glyph: Texture2D
var shortcut := ""
var plate := Style.box(Color("#101a2bf9"), Color("#526581"),0,0,8)
var keycap := Style.box(Color("#211f2e"), Color("#bc838b"),0,0,4)
var block := Style.box(Color("#ff8687"),Color("#ffb1ab"),0,0,3)

func _init() -> void:
	size = Vector2(346,56)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.shadow_size = 5
	plate.shadow_color = Color("#06091566")
	stop.name = "InterruptAction"
	stop.focus_mode = Control.FOCUS_NONE
	stop.accessibility_name = "打断行动"
	stop.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	stop.add_theme_stylebox_override("normal",Style.box(Color("#3b2634"),Color("#925465"),0,0,6))
	stop.add_theme_stylebox_override("hover",Style.box(Color("#643445"),Color("#ff9796"),0,0,6))
	stop.add_theme_stylebox_override("pressed",Style.box(Color("#8e3847"),Color("#ffc4bb"),0,0,6))
	stop.draw.connect(_draw_stop)
	add_child(stop)
	hide()
	stop.hide()

func _draw_stop() -> void:
	var middle := stop.size * .5
	var center := middle if shortcut.is_empty() else Vector2(21,middle.y)
	stop.draw_style_box(block,Rect2(center-Vector2(8,8),Vector2(16,16)))
	if shortcut.is_empty(): return
	var cap := Rect2(38,middle.y-13,stop.size.x-47,26)
	stop.draw_style_box(keycap,cap)
	var points := Keys.fit_key(Face.BodyFont,shortcut,cap.size.x-4,17)
	stop.draw_string(Face.BodyFont,cap.position+Vector2(0,13+points*.36),shortcut,HORIZONTAL_ALIGNMENT_CENTER,cap.size.x,points,Color("#ffe0dd"))

func present(hud, key: String) -> void:
	if shortcut != key or not visible:
		shortcut = key
		stop.size = Vector2(54 if key.is_empty() else 80,48)
		stop.position = Vector2(size.x-stop.size.x-4,4)
		stop.queue_redraw()
	show()
	stop.show()
	var actor = hud.player
	var field = hud.factory
	var spell = actor.casting
	var shown_spell = spell if spell else field.aimed_spell
	accessibility_description = shown_spell.required_parts_text() if shown_spell else ""
	if spell:
		var duration: float = actor.cast_windup_seconds(spell)
		if spell == actor.BOLT and (duration == 0 or actor.cast_progress >= 1):
			_set_action("魔法弹蓄力",actor.bolt_charge,Face.spell_texture(spell))
		elif actor.charging_burst():
			var label := "点击引爆" if actor.burst_aiming else ("松开选点" if actor.burst_capped else "蓄力中")
			_set_action(label, actor.cast_progress, Face.spell_texture(spell), "×%.1f" % actor.Talents.Skills.burst_power(actor.cast_progress))
		else:
			var left := ceilf(duration * (1.0-actor.cast_progress)*10.0)*0.1
			_set_action(spell.resource_name,actor.cast_progress,Face.spell_texture(spell),"%.1fs" % left)
	elif field.aimed_spell == actor.Talents.BURST and not actor.ready_burst.is_empty():
		_set_action("点击引爆", 1.0, Face.spell_texture(field.aimed_spell), "×%.1f" % actor.Talents.Skills.BURST_POWER)
	elif field.aimed_spell:
		_set_action(field.aimed_spell.resource_name,-1,Face.spell_texture(field.aimed_spell))
	elif actor.escape.target:
		var puncturing: bool = actor.body.needs_puncture(actor.escape.suit_hand_site)
		_set_action("刺破" if puncturing else MethodNames[actor.escape.method],actor.escape.progress)
	elif field.bed.transferring:
		_set_action("下床" if field.bed.on_surface else "上床",field.bed.elapsed / field.bed.duration(actor))
	elif actor.posture_target >= 0:
		_set_action(PoseNames[actor.posture_target],actor.posture_progress,Face.symbol_texture(PoseIcons[actor.posture_target]))
	elif actor.transfer_destination >= 0:
		_set_action("道具换位",actor.transfer_progress)
	elif field.channel:
		var spring = field.channel
		_set_action("吸收魔力",1.0-spring.remaining / float(spring.CAPACITIES[spring.grade]),spring.Wisp)
	elif field.hold_target:
		var prompt = hud.nudge_prompt if field._nudging else hud.door_prompt
		_set_action(prompt.text if not prompt.text.is_empty() else "交互",field.hold_progress())
	elif actor.bolt_pending:
		_set_action("魔法弹",-1,Face.spell_texture(actor.BOLT))
	else:
		_set_action("投掷",-1)

func _set_action(label_text: String, progress: float, icon: Texture2D = null, timer := "") -> void:
	title = tr(label_text)
	accessibility_name = title
	glyph = icon
	fraction = progress
	value = timer if timer != "" or progress < 0 else "%d%%" % floori(progress*100)
	queue_redraw()

func _draw() -> void:
	draw_style_box(plate,Rect2(Vector2.ZERO,size))
	var right := stop.position.x - 13
	var x := 14.0
	if glyph:
		draw_texture_rect(glyph,Rect2(11,11,34,34),false)
		x = 54.0
	draw_string(Face.BodyFont,Vector2(x,27 if fraction >= 0 else 35),title,HORIZONTAL_ALIGNMENT_LEFT,right-x-(56 if value else 0),19,Style.Paper)
	if fraction < 0: return
	draw_string(Face.BodyFont,Vector2(right-56,27),value,HORIZONTAL_ALIGNMENT_RIGHT,56,17,Style.Mint)
	var start := Vector2(x,40)
	draw_line(start,Vector2(right,40),Color("#39495f"),5)
	var end := start + Vector2((right-x)*clampf(fraction,0,1),0)
	draw_line(start,end,Style.Mint,5)
	draw_line(end-Vector2(0,4),end+Vector2(0,4),Style.Paper,2)
