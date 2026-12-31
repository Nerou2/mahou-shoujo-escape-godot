extends StaticBody2D

const Rooms := preload("res://factory/rooms.gd")
const MapFloor := preload("res://search_floor.gd")
const Height := preload("res://items/item.gd").Height
const FontFace := preload("res://factory/art/fonts/body.otf")
const FLASH_SECONDS := 0.4

# The post only participates in melee. It never enters patrol, alert or loot logic.
var hull_radius := 6.5
var heights := Height.LOW | Height.MEDIUM | Height.HIGH
var health := 1
var hits := 0
var total_damage := 0
var _flash := 0.0
var _damage := 0

func _ready() -> void:
	if not preload("res://factory/build_mode.gd").allows_tools() or not get_parent().debug_factory:
		queue_free()
		return
	position = get_parent().get_node("Floor").local_world(Rooms.START,132.5,365.5)
	var hull := CircleShape2D.new()
	hull.radius = hull_radius
	var hitbox := CollisionShape2D.new()
	hitbox.shape = hull
	add_child(hitbox)
	add_to_group(&"melee_targets")
	set_process(false)

func take_hit(damage: int, _knock_down: bool) -> void:
	hits += 1
	total_damage += damage
	get_parent().player.reveal_on_damage(damage)
	_damage = damage
	_flash = FLASH_SECONDS
	get_parent().player.action_reported.emit(tr("木柱 · 伤害 %d　累计 %d") % [damage, total_damage], &"info")
	set_process(true)
	queue_redraw()

func _process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta)
	set_process(_flash > 0.0)
	queue_redraw()

func _draw() -> void:
	var ink := Color("#24202b")
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * 0.5)
	# Iron base, four bolts and a painted target on the cut end of the log.
	draw_rect(Rect2(-11,-11,22,22), ink)
	draw_rect(Rect2(-10,-10,20,20), Color("#596575"))
	for x in [-9,8]:
		for y in [-9,8]:
			draw_rect(Rect2(x,y,2,2), Color("#c4d0cf"))
	var rings := [ink, Color("#78462f"), Color("#edb674"), Color("#ab663d"), Color("#ffc885"),
		Color("#b57345"), Color("#f5d9a4"), Color("#b74432"), Color("#b74432"), Color("#ffebae"), Color("#b74432")]
	for i in rings.size():
		draw_circle(Vector2.ZERO, 12-i, rings[i])
	for dir in [Vector2.UP, Vector2.LEFT, Vector2(0.8,0.6)]:
		draw_line(dir*8, dir*11, Color("#654334"), 1)
	if _flash <= 0: return
	var phase := 1.0 - _flash / FLASH_SECONDS
	draw_circle(Vector2.ZERO, 12, Color(1,0.96,0.78,maxf(0,0.8-phase*3)))
	var at := Vector2(-20,-17-10*phase)
	var label := str(_damage)
	draw_string_outline(FontFace,at,label,HORIZONTAL_ALIGNMENT_CENTER,40,14,3,ink)
	draw_string(FontFace,at,label,HORIZONTAL_ALIGNMENT_CENTER,40,14,Color("#ffe8a4"))
