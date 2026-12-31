extends ColorRect

const Pleasure := preload("res://player/pleasure.gd")
const Vital := preload("res://factory/vital_meter.gd")
const Echo := preload("res://factory/pleasure_echo.gd")
var echo: Echo
const Rose := Color("#ff588e")
const Lilac := Color("#cb92ff")
const Mint := Color("#81eadc")
var meter: Pleasure
var gauge: Vital
var heart_audio := preload("res://factory/heart_audio.gd").new()
var glow := ShaderMaterial.new()
var target := 0.0
var _level := 0.0
var _gain := 0.0
var _ripple := 0.0
var _release := 0.0
var _tint := Rose
var _locked := false
var _mark_left := 0.0

func _init(player: Echo.Actor, heart: Vital) -> void:
	echo = Echo.new(player)
	meter = player.pleasure
	gauge = heart
	name = "PleasureVignette"
	process_mode = Node.PROCESS_MODE_PAUSABLE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.shader = preload("res://factory/pleasure_vignette.gdshader")
	material = glow

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(heart_audio)
	echo.actor.disrupted.connect(_disrupted)
	meter.value_changed.connect(_change)
	meter.changed.connect(sync)
	_change(0.0)

func _change(amount: float) -> void:
	target = clampf(meter.value / meter.maximum, 0.0, 1.0)
	if amount == 0.0:
		# The restore notification is a snapshot. Never replay a hit or a release.
		_locked = meter.lock_left > 0.0
		_mark_left = meter.mark_left
		echo.reset()
		gauge.display_pleasure(meter,true)
		_level = target
		_gain = 0.0
		_ripple = 0.0
		_release = 0.0
		_tint = _tone()
	elif amount > 0.0 and not _picking():
		_gain = minf(1.0, _gain + amount * 6.0 / meter.maximum)
		if target < 1.0: echo.accumulate(amount / meter.maximum)
		if target < 1.0 and meter.penalty() and meter.value-amount <= meter.maximum*.5:
			echo.play(Echo.Cue.HIGH)
	sync()
	if amount == 0.0: _process(0.0)

func _picking() -> bool:
	# The lockpick trial advances motors on its own canvas while this one is paused.
	return get_tree().paused and echo.actor.external_qte_release.is_valid()

func _disrupted(cause: Echo.Actor.Disruption) -> void:
	# A high pulse can interrupt mid-cycle without a new motor start.
	if cause == Echo.Actor.Disruption.MOTOR and _ripple < .99: vibrate()

func vibrate() -> void:
	if meter.lock_left > 0.0 or _picking(): return
	# Start signals from simultaneous motors share the same wave.
	_ripple = 1.0
	echo.play(Echo.Cue.MOTOR)
	sync()

func sync() -> void:
	if meter.mark_left > _mark_left and meter.lock_left <= 0.0:
		echo.play(Echo.Cue.MARK)
	_mark_left = meter.mark_left
	if not _locked and meter.lock_left > 0.0:
		echo.reset(true)
		_gain = 0.0
		_ripple = 0.0
		_release = 0.0
	elif _locked and meter.lock_left <= 0.0 and meter.after_left > 0.0:
		_release = 1.0
		echo.play(Echo.Cue.RECOVERY)
	_locked = meter.lock_left > 0.0
	if not visible and (target > 0.0 or _locked or _ripple > 0.0 or _release > 0.0 or meter.calm_left > 0.0):
		show()
		set_process(true)

func _tone() -> Color:
	if meter.calm_left > 0.0: return Mint
	if meter.lock_left > 0.0: return Rose
	if meter.tolerance_level: return Lilac.lerp(Mint,.35+.16*meter.tolerance_level)
	if meter.after_left > 0.0: return Lilac.lerp(Rose,target*.8)
	return Color("#e066c4") if meter.marked else Rose

func _process(delta: float) -> void:
	var high := smoothstep(.5,1.0,target)
	var resting := meter.calm_left > 0.0
	heart_audio.tick(delta,target,resting,meter)
	var peak := .55 * smoothstep(0.0,.5,meter.lock_left) if _locked else 0.0
	var base := maxf(target,peak)
	if resting: base = .13 * smoothstep(0.0,1.0,meter.calm_left) + target*.2
	_level = move_toward(_level,base,delta*3.4)
	_gain = maxf(0.0,_gain-delta*2.7)
	_ripple = maxf(0.0,_ripple-delta*2.2)
	_release = maxf(0.0,_release-delta*.74)
	_tint = _tint.lerp(_tone(),1.0-exp(-delta*8))
	var beat := gauge.heartbeat*(.2+.8*high) if not _locked and not resting else 0.0
	var intensity := _level*(.62+.20*high+.19*beat)+.25*_gain+.36*_release
	color = Color(_tint,clampf(intensity,0.0,1.0))
	if intensity <= 0.0 and _ripple <= 0.0 and not _locked and target <= 0.0 and not resting:
		hide()
		set_process(false)
		return
	glow.set_shader_parameter(&"impulse", Vector4(_ripple,_release,beat,_gain))
