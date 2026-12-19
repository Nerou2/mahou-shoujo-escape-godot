extends "res://player/player.gd"
var lead_control
var rescue_target


func _valid_cast_lock(spell: Spell, point: StringName, target: Variant) -> bool:
	if is_instance_valid(rescue_target) and target == rescue_target:
		return spell == unlock_spell() and point == &"" and rescue_target.valid_cast()
	return super._valid_cast_lock(spell, point, target)


var room_down = false
var chat_active = false


func _input(event: InputEvent) -> void:
	if not room_down and not chat_active:
		super._input(event)


func _physics_process(delta: float) -> void:
	if room_down or chat_active:
		velocity = Vector2.ZERO
		if is_instance_valid(lead_control):
			lead_control.pull(self, delta)
		return
	super._physics_process(delta)
	if is_instance_valid(lead_control):
		lead_control.pull(self, delta)
