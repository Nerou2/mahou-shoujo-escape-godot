extends Node2D

const Bolt := preload("res://factory/magic_bolt.gd")
const Gun := Bolt.Moves.Firearm
@onready var stage = get_parent()
@onready var actor = stage.player
@onready var ray := Bolt.make_ray(actor)
var tip := Vector2.ZERO
var marked := false
var ready_to_fire := false

func _init() -> void:
	name = "SniperSight"
	z_index = 2
	process_physics_priority = 5
	hide()

func _physics_process(_delta: float) -> void:
	var moves = actor.techniques
	visible = moves.allowed(moves.Move.PUNCH) and not (actor.body.trait_of("blinded") > 0 or actor.locked or actor.recovery_stage() < actor.Recovery.ACTIVE or actor.posture_target >= 0 or actor.casting or stage.aimed_spell or stage.throw_button.button_pressed)
	if not visible: return
	global_position = actor.marker.global_position
	var direction: Vector2 = stage.firearm_direction(global_position, Vector2.UP.rotated(actor.marker.global_rotation))
	var end := global_position + direction * Gun.RANGE[Gun.SNIPER]
	var hit := Bolt.trace(stage,ray,global_position,end)
	tip = hit.get("position",end) - global_position
	marked = hit.get("collider") is Bolt.Patrol and hit.collider.visible
	ready_to_fire = moves.rounds > 0 and moves.punch_recovery() <= 0.000001 and moves.ready_for(moves.Move.PUNCH)
	queue_redraw()

func _draw() -> void:
	var length := tip.length()
	if length < 1.0: return
	var start := tip.normalized() * minf(12.0,length)
	var color: Color = Color("#ff8278") if marked else Gun.TINT[Gun.SNIPER]
	var strength := 1.0 if ready_to_fire else 0.33
	draw_line(start,tip,Color(color,0.22*strength),1.3,true)
	draw_line(start,tip,Color(color,0.95*strength),0.42,true)
	draw_circle(tip,1.7,Color(color,0.34*strength))
	draw_circle(tip,0.71,Color(Color.WHITE,strength))
	if marked and ready_to_fire:
		draw_arc(tip,2.3,0,TAU,20,color,0.46,true)
