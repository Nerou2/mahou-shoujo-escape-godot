extends HBoxContainer

const Keys := preload("res://factory/key_bindings.gd")

const Actor := preload("res://player/player.gd")
const Move := Actor.Techniques.Move
const Firearm := Actor.Techniques.Firearm
const Weapons := preload("res://factory/art/commands/firearms.svg")
const CommandFace := preload("res://factory/command_face.gd")
@onready var actor: Actor = $"../../../Player"
@onready var device = $"../../../InputDevice"
var punch := Button.new()
var kick := Button.new()
var punch_pending: ReferenceRect
var kick_pending: ReferenceRect
var punch_face := CommandFace.new()
var kick_face := CommandFace.new()
var punch_cd: ProgressBar
var mode := Button.new()
var boost := Button.new()
var switches := BoxContainer.new()
var _kick_down := false
var _pointer_punch := false
var _key_punch := false

func _ready() -> void:
	for button in [punch, kick]:
		button.focus_mode = Control.FOCUS_NONE
		button.gui_input.connect(_blocked_input.bind(Move.PUNCH if button == punch else Move.KICK))
		add_child(button)
		(punch_face if button == punch else kick_face).mount(button, &"punch" if button == punch else &"kick")
	actor.techniques.strike.connect(_strike.unbind(4))
	actor.techniques.contact.connect(_contact)
	punch_pending = CommandFace.pending_border(punch)
	kick_pending = CommandFace.pending_border(kick)
	punch.button_down.connect(_mouse_punch.bind(true))
	punch.button_up.connect(_mouse_punch.bind(false))
	kick.button_down.connect(func(): actor.techniques.kick_requested = true)
	punch_cd = ProgressBar.new()
	CommandFace.mount_progress(punch, punch_cd)
	var rank := actor.techniques.gun_rank
	if rank:
		var icon := AtlasTexture.new()
		icon.atlas = Weapons
		icon.region = Rect2((rank-1)*256,0,256,128)
		icon.filter_clip = true
		punch_face.weapon_icon = icon
	if actor.techniques.wave_rank:
		var raised_switches: bool = $"../MagicHUD".needs_two_rows()
		switches.vertical = not raised_switches
		switches.add_theme_constant_override("separation", 4 if raised_switches else 2)
		if raised_switches:
			# Keep visibility and input inherited from this bar without taking a third column.
			var upper := Node2D.new()
			add_child(upper)
			upper.add_child(switches)
			resized.connect(_place_switches)
			_place_switches()
		else:
			add_child(switches)
			move_child(switches,1)
		for button: Button in [mode,boost]:
			button.focus_mode = Control.FOCUS_NONE
			button.toggle_mode = true
			button.custom_minimum_size.x = 68
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.size_flags_vertical = Control.SIZE_EXPAND_FILL
			button.add_theme_font_size_override("font_size", 16)
			CommandFace.skin(button)
			switches.add_child(button)
		boost.visible = actor.techniques.wave_rank >= 3
		mode.toggled.connect(func(on):
			actor.techniques.cancel_input()
			actor.techniques.ranged = on)
		boost.toggled.connect(func(on):
			actor.techniques.cancel_input()
			actor.techniques.empowered = on)
	else:
		mode.free()
		boost.free()
		switches.free()
	device.changed.connect(_labels)
	_labels()
	_refresh()

func _place_switches() -> void:
	switches.position = Vector2(0,-70)
	switches.size = Vector2(size.x,64)

func _strike(move: Move) -> void:
	(punch_face if move == Move.PUNCH else kick_face).strike()

func _contact(move: Move) -> void:
	(punch_face if move == Move.PUNCH else kick_face).hit()

func _labels() -> void:
	if actor.techniques.wave_rank:
		mode.tooltip_text = tr("远程冷却 %s 秒") % str(actor.skill_cooldown(Actor.Techniques.WAVE_COOLDOWN))
		boost.tooltip_text = tr("每拳 %d 魔力 · 伤害 +50%% · 击退增强") % Actor.Techniques.WAVE_MANA
	var title := "波动拳" if actor.techniques.wave_rank else "近身打"
	var rank := actor.techniques.gun_rank
	if rank: title = Firearm.NAMES[rank]
	punch.accessibility_name = tr(title)
	kick.accessibility_name = tr("飞踢")
	punch.text = title if device.using_touch else "%s  %s" % ["LT" if device.using_gamepad else Keys.label(&"punch"),tr(title)]
	kick.text = tr("飞踢") if device.using_touch else tr("%s  飞踢") % ("RT" if device.using_gamepad else Keys.label(&"kick"))
	punch.accessibility_description = tr("按住连打，近战自动瞄准，远程向前发射。" if actor.techniques.wave_rank else "按住连打 · 自动瞄准")
	if rank:
		punch.accessibility_description = tr("按住连射，空弹时再按一次装填。" if rank == Firearm.RIFLE else "点按射击，空弹时再按一次装填。")
	kick.accessibility_description = tr("优先踢向前方最近的敌人。")

func describe_move(preview: Control) -> void:
	var button: Button = preview.source
	var fist := button == punch
	var move := Move.PUNCH if fist else Move.KICK
	var moves := actor.techniques
	var interval := moves.punch_interval() if fist else moves.kick_interval()
	if fist and moves.gun_rank:
		var rank := moves.gun_rank
		var badge := tr("%d / %d 发　装填 %d 魔力 / 发") % [moves.rounds,actor.build.magazine_capacity(),Firearm.MANA[rank]]
		var stats := tr("伤害 %d　射程 %d 米　间隔 %s 秒") % [Firearm.DAMAGE[rank],Firearm.RANGE[rank] / preload("res://factory/patrol.gd").UNITS_PER_METRE,str(interval)]
		preview.present(punch_face.weapon_icon,button.accessibility_name,badge,button.accessibility_description,stats,_blocked_reason(move) if button.disabled else "")
		return
	var cost := moves.PUNCH_DRAIN * interval if fist else moves.KICK_COST
	var badge := tr("%s 体力") % String.num(snappedf(cost,.01)).trim_suffix(".0")
	if fist and moves.strong_wave: badge += tr("　%d 魔力") % moves.WAVE_MANA
	if fist and moves.ranged_wave: interval = maxf(interval,actor.skill_cooldown(moves.WAVE_COOLDOWN))
	var effect := button.accessibility_description
	if not fist and actor.posture == Actor.Posture.SITTING:
		var damage := moves.seated_kick_damage()
		effect = tr("坐姿踢击造成 %d 点伤害。") % damage if damage else tr("坐姿踢击不造成伤害。")
	preview.present(CommandFace.symbol_texture(&"punch" if fist else &"kick"), button.accessibility_name,
			badge, effect, tr("间隔 %s 秒") % String.num(snappedf(interval,.01)).trim_suffix(".0"), _blocked_reason(move) if button.disabled else "")

func _blocked_input(event: InputEvent, move: Move) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_report_attempt(move)

func _report_attempt(move: Move) -> void:
	if actor.techniques.accepts_press(move): return
	var label := punch.accessibility_name if move == Move.PUNCH else kick.accessibility_name
	var reason := tr(_blocked_reason(move))
	actor.report_action("%s · %s" % [label, reason], &"blocked", punch_face.weapon_icon if move == Move.PUNCH and punch_face.weapon_icon else CommandFace.symbol_texture(&"punch" if move == Move.PUNCH else &"kick"), reason)

func _blocked_reason(move: Move) -> String:
	var reason := "动作进行中"
	if not actor.techniques.allowed(move):
		reason = "需要站立" if move == Move.PUNCH and actor.posture != Actor.Posture.STANDING else "行动受限"
		if actor.posture == Actor.Posture.SUPINE and move == Move.KICK: reason = "先坐起来"
	elif actor.inventory.handle_slot >= 0:
		reason = "先松开把手"
	elif actor.recovery_stage() < Actor.Recovery.ACTIVE:
		reason = actor.recovery_block(Actor.Recovery.ACTIVE)
	elif move == Move.PUNCH and actor.techniques.gun_rank:
		if not actor.techniques.rounds and actor.mana < Firearm.MANA[actor.techniques.gun_rank]: return "魔力不足"
	elif move == Move.PUNCH and actor.techniques.strong_wave and actor.mana < Actor.Techniques.WAVE_MANA:
		reason = "魔力不足，关闭强化可继续出拳"
	elif move == Move.PUNCH and actor.techniques.ranged_wave and actor.techniques.wave_left > 0.0:
		reason = "还在冷却"
	elif move == Move.KICK and actor.techniques.kick_left > 0.0:
		reason = "还在冷却"
	elif actor.stamina_budget() < (Actor.Techniques.KICK_COST if move == Move.KICK else Actor.Techniques.PUNCH_DRAIN * actor.techniques.punch_interval()):
		reason = "体力不足"
	return reason

func _mouse_punch(down: bool) -> void:
	_pointer_punch = down
	actor.techniques.punch_held = down or _key_punch

func _input(event: InputEvent) -> void:
	if event.is_echo(): return
	if event.is_action("punch"):
		if not _key_punch and event.is_action_pressed("punch"): _report_attempt(Move.PUNCH)
		_key_punch = event.is_action_pressed("punch")
		actor.techniques.punch_held = _key_punch or _pointer_punch
		get_viewport().set_input_as_handled()
	elif event.is_action("kick"):
		var down := event.is_action_pressed("kick")
		if down and not _kick_down:
			_report_attempt(Move.KICK)
			actor.techniques.kick_requested = actor.techniques.accepts_press(Move.KICK)
		_kick_down = down
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_labels()
	if what in [NOTIFICATION_PAUSED, NOTIFICATION_DISABLED, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_key_punch = false
		_pointer_punch = false
		_kick_down = false
		if is_node_ready():
			actor.techniques.cancel_input()

func _process(_delta: float) -> void:
	_refresh()

func _refresh() -> void:
	var moves := actor.techniques
	if moves.gun_rank:
		var label := "%d/%d" % [moves.rounds,actor.build.magazine_capacity()]
		if moves.reloading: label = tr("上膛中")
		elif not moves.rounds: label = tr("装填")
		if label != punch_face.ammunition:
			punch_face.ammunition = label
			punch_face.ammo_tint = Firearm.TINT[moves.gun_rank] if moves.rounds else CommandFace.Style.Gold
			punch_face.queue_redraw()
	if moves.wave_rank:
		mode.set_pressed_no_signal(moves.ranged)
		boost.set_pressed_no_signal(moves.empowered)
		mode.text = "远程" if moves.ranged else "近战"
		boost.text = "强化开" if moves.empowered else "强化关"
	punch.disabled = not moves.accepts_press(Move.PUNCH)
	kick.disabled = not moves.accepts_press(Move.KICK)
	var recovery := moves.punch_recovery()
	punch_pending.visible = not punch.disabled and moves.pending(Move.PUNCH) and recovery <= moves.PRESS_WINDOW
	kick_pending.visible = not kick.disabled and moves.pending(Move.KICK)
	var wave := moves.wave_left if moves.ranged_wave else 0.0
	punch_face.show_recovery(wave, actor.skill_cooldown(moves.WAVE_COOLDOWN) if moves.ranged_wave else 0.0)
	kick_face.show_recovery(moves.kick_left, moves.kick_duration)
	punch_cd.visible = recovery > 0.000001 and wave <= 0
	if punch_cd.visible:
		var duration: float = Firearm.RELOAD[moves.gun_rank] if moves.reloading else moves.punch_interval()
		if moves.swing == Move.KICK and moves.swing_left == recovery: duration = moves.swing_seconds()
		punch_cd.value = 1.0 - recovery / duration
		punch_cd.self_modulate = Color.WHITE if recovery <= moves.PRESS_WINDOW else Color("#8793ac")
