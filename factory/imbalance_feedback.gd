extends Node

const Meter := preload("res://player/pleasure.gd")
const Posture := preload("res://player/player.gd").Posture
const Splash := preload("res://factory/mana_splash.gd")
const Playfield := preload("res://factory/playfield.gd")
const Speaker := preload("res://factory/hero_voice.gd")
const Body := preload("res://player/body_parts.gd")
const Binding := preload("res://player/restraint.gd")
const WEIGHT := [1.0, 0.75, 0.45, 0.20]

var actor
var voice
var water := Splash.new()
var _cutin: Control
var _due := -1.0
var _strength := 1.0
var _tension := 0.0

func install(hud, speaker, player, feed, cutin: Control) -> void:
	actor = player
	voice = speaker
	process_mode = Node.PROCESS_MODE_PAUSABLE
	hud.add_child(self)
	_cutin = cutin
	hud.add_child(water)
	hud.move_child(water, cutin.get_index() + 1)
	water.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	actor.pleasure.value_changed.connect(_charge)
	feed.climax_line_selected.connect(_schedule.unbind(1))

func _charge(amount: float) -> void:
	if amount > 0.0:
		water.charge(amount / maxf(actor.pleasure.maximum, 0.001))

func _weight() -> float:
	var total := 0.0
	for point in actor.body._worn:
		var item: Binding = actor.body._worn[point]
		if item.trait_of("accessory") or item.kind == Binding.Kind.GARTER:
			continue
		total += Body._coverage_count(point) * float(WEIGHT[item.state()])
	return clampf(total / 12.0, 0.0, 1.0)

func _set_levels() -> void:
	var p = actor.pleasure
	_strength = 1.0
	if p.voice == Meter.Voice.QUIET: _strength = .60
	elif p.voice == Meter.Voice.OVERWHELMED: _strength = 1.15
	_tension = _weight()

func _schedule() -> void:
	_set_levels()
	var p = actor.pleasure
	var duration := 2.5
	if voice.playing and voice.stream and voice.active_priority == Speaker.Priority.CLIMAX:
		duration = voice.stream.get_length()/maxf(.01,voice.pitch_scale)
	_due = minf(duration*.62,maxf(0.0,p.lock_left-.45))

func pending_delay() -> float:
	return _due

func restore(delay: float) -> void:
	_due = -1.0
	var p = actor.pleasure
	if delay >= 0.0 and p.lock_left > 0.0 and p.voice != Meter.Voice.WAITING:
		_set_levels()
		_due = delay

func _physics_process(delta: float) -> void:
	var locked: bool = actor.pleasure.lock_left > 0
	if _due >= 0.0:
		_due -= delta
		if _due <= 0.0:
			water.burst(_strength, _tension)
			_due = -1.0
	match actor.posture:
		Posture.CROUCHING: water.set_flow(Vector2(0.72, 1.35))
		Posture.SITTING: water.set_flow(Vector2(0.50, 1.90))
		Posture.SUPINE: water.set_flow(Vector2(0.27, 3.0))
		_: water.set_flow(Vector2.ONE)
	water.advance(delta,locked)
	if water.visible and _cutin != null:
		_fit_water()

func _fit_water() -> void:
	var hud = get_parent()
	var factory = hud.factory
	var stage: Rect2 = _cutin.stage
	water.begin_guards(stage.grow_side(SIDE_TOP, -Playfield.HEADER))
	for panel in [factory.minimap, factory.mission, hud.door_prompt, hud.nudge_prompt,
			hud.action_strip, _cutin.prompt, hud.get_node_or_null("ImbalanceCaption")]:
		if panel != null and panel.is_visible_in_tree():
			water.protect(panel.get_global_rect().grow(3.0))
	if _cutin.visible:
		var card: Rect2 = _cutin.card
		water.protect(Rect2(card.position.x, card.end.y, card.size.x, 13.0))
	var aim = factory.area_aim
	if aim.is_visible_in_tree() and aim.target.is_finite():
		var center: Vector2 = aim.get_global_transform_with_canvas() * aim.target
		water.protect(Rect2(center, Vector2.ZERO).grow(28.0))
	# Match already visible units only. Never reveal an occluded enemy by its mask.
	for unit in factory.get_node("PatrolEncounter").units:
		if is_instance_valid(unit) and unit.is_visible_in_tree():
			_protect_unit(unit, unit.hull_radius + 3.0)
	for arm in factory.capture_arms:
		if is_instance_valid(arm) and arm.is_visible_in_tree():
			_protect_unit(arm, 12.0)

func _protect_unit(unit: Node2D, radius: float) -> void:
	var pose := unit.get_global_transform_with_canvas()
	water.protect(Rect2(pose.origin, Vector2.ZERO).grow(radius * pose.x.length()))
