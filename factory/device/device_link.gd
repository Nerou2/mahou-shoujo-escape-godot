extends Node
# Adapted from haimian667's PR #4 (065593e73648), multiplayer/device/device_link.gd.
# Extended to DG-LAB 4 (V4) per-device Hit and Empathy modes for COYOTE_030 and OVC_1.
signal pairing_changed(paired: bool)
signal devices_changed

const Options := preload("res://factory/display_options.gd")
const Binding := preload("res://player/restraint.gd")
const CoyoteWaves := preload("res://factory/device/coyote_waveforms.gd")
const OvcWaves := preload("res://factory/device/ovc_waveforms.gd")
const ShockCollar := preload("res://player/shock_collar.gd")

const RELAY = "wss://trex.dungeon-lab.cn/v4"
const SAFETY_PAGES = 3
const SCAN_MS = 90000
const MAX_FRAME = 32768
const DEFAULT_LIMIT = 0
const MAX_LIMIT = 200
const REF_DAMAGE = 25.0
const MIN_DAMAGE_SCALE = 0.25
const MIN_PULSE_MS = 100
const MIN_DURATION_MS = 500
const MAX_DURATION_MS = 3000
const TEST_DURATION_MS = 1000
const EMPATHY_DURATION_MS = 1500
const EMPATHY_REFRESH_MS = 1000
const SHOCK_BINDING := &"shock_collar"
const MOTOR_LIGHT := [0.0, 0.28, 0.62, 1.0]
const LOST = "配对已断开，请检查网络或 App 后重新扫码。"
const DEVICE_LABELS := {
	"COYOTE_030": "郊狼 3.0",
	"COYOTE_020": "郊狼 2.0",
	"OVC_1": "负鼠 1.0",
	"PANTHER_1": "豹走棒 1.0",
	"BMTR_1": "灵猫 1.0",
}
static var TOY_BINDINGS := [
	{"id": &"strongest", "name": "最强玩具"},
	{"id": &"nipples", "name": "震动乳环"},
	{"id": &"wand", "name": "震动棒"},
	{"id": Binding.INSERT, "name": String(Binding.Traits.row(Binding.Kind.INSERT_WAND).name)},
	{"id": &"egg_1", "name": "跳蛋 1"},
	{"id": &"egg_2", "name": "跳蛋 2"},
	{"id": &"egg_3", "name": "跳蛋 3"},
	{"id": SHOCK_BINDING, "name": "电击项圈"},
]

enum { IDLE, CONNECTING, SCAN, PAIRED }
enum Mode { NONE, EMPATHY, HIT }

var phase = IDLE
var acknowledged = 0
var connection
var local_id = ""
var peer_id = ""
var notice = ""
var deadline = 0
var last_packet = 0
var next_ping = 0
var missed = 0
var devices = {}
var last_status = 0

# Per-device persisted configs keyed by slotId (never stores ephemeral pairing IDs).
var device_configs: Dictionary = {}
var editing_slot := ""
var last_op_error := ""
var output_active := false
var _hit_last_ms: Dictionary = {}
var _empathy_state: Dictionary = {}
var _req_counter := 0
var _loaded_path := ""
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	set_process(false)
	rng.randomize()
	load_settings()


func _process(_delta: float) -> void:
	poll(Time.get_ticks_msec())


func _exit_tree() -> void:
	reset()


static func _valid_binding_id(raw: String) -> StringName:
	for row: Dictionary in TOY_BINDINGS:
		if String(row.id) == raw:
			return row.id
	return &"strongest"


static func toy_binding_index(id: StringName) -> int:
	for i in TOY_BINDINGS.size():
		if TOY_BINDINGS[i].id == id:
			return i
	return 0


static func _default_config_for(dev_type: String) -> Dictionary:
	if dev_type not in ["COYOTE_030", "OVC_1"]:
		return {}
	var default_wave: StringName = &"pulse" if dev_type == "COYOTE_030" else &"alarm"
	return {
		"type": dev_type,
		"enabled": false,
		"ab_sync": false,
		"mode": Mode.NONE,
		"duration_ms": 1000,
		"channels": [
			{"enabled": false, "strength": 0, "cap": DEFAULT_LIMIT, "waveform": default_wave, "binding": &"strongest", "follow": true, "random": false, "rand_min": 0},
			{"enabled": false, "strength": 0, "cap": DEFAULT_LIMIT, "waveform": default_wave, "binding": &"strongest", "follow": true, "random": false, "rand_min": 0},
		],
	}


static func _sanitize_config(dev_type: String, raw: Dictionary) -> Dictionary:
	var cfg := _default_config_for(dev_type)
	if cfg.is_empty():
		return {}
	var m := int(raw.get("mode", Mode.NONE))
	cfg.mode = m if m in [Mode.NONE, Mode.EMPATHY, Mode.HIT] else Mode.NONE
	cfg.duration_ms = clampi(int(raw.get("duration_ms", 1000)), MIN_DURATION_MS, MAX_DURATION_MS)
	var chans = raw.get("channels", [])
	if chans is Array:
		for ch in mini(2, chans.size()):
			var row = chans[ch]
			if not row is Dictionary: continue
			var wave_id: StringName
			if dev_type == "OVC_1":
				wave_id = OvcWaves.find(StringName(str(row.get("waveform", "alarm")))).id
			else:
				wave_id = CoyoteWaves.find(StringName(str(row.get("waveform", "pulse")))).id
			cfg.channels[ch] = {
				"enabled": bool(row.get("enabled", false)),
				"strength": clampi(int(row.get("strength", 0)), 0, MAX_LIMIT),
				"cap": clampi(int(row.get("cap", DEFAULT_LIMIT)), 0, MAX_LIMIT),
				"waveform": wave_id,
				"binding": _valid_binding_id(str(row.get("binding", "strongest"))),
				"follow": bool(row.get("follow", true)),
				"random": bool(row.get("random", false)),
				"rand_min": clampi(int(row.get("rand_min", 0)), 0, MAX_LIMIT),
			}
	# Output authorization lasts only for this pairing.
	cfg.ab_sync = bool(raw.get("ab_sync", false))
	if cfg.ab_sync:
		_mirror_a_to_b(cfg)
	return cfg


func load_settings() -> void:
	_loaded_path = Options.settings_path
	device_configs.clear()
	var cfg := ConfigFile.new()
	if cfg.load(_loaded_path) != OK:
		return
	if cfg.has_section_key("device", "configs"):
		var saved = cfg.get_value("device", "configs", {})
		if saved is Dictionary:
			for slot_id in saved:
				if not slot_id is String or slot_id.is_empty() or slot_id.length() > 96:
					continue
				var entry = saved[slot_id]
				if not entry is Dictionary:
					continue
				var clean := _sanitize_config(str(entry.get("type", "")), entry)
				if not clean.is_empty():
					device_configs[slot_id] = clean
		return
	# Migrate legacy single-device config if present.
	if cfg.has_section_key("device", "config"):
		var legacy = cfg.get_value("device", "config", {})
		if legacy is Dictionary:
			var legacy_slot := str(legacy.get("target_slot", ""))
			if not legacy_slot.is_empty() and legacy_slot.length() <= 96:
				var migrated := _sanitize_config("COYOTE_030", legacy)
				if not migrated.is_empty():
					device_configs[legacy_slot] = migrated


func save_settings() -> bool:
	var out := {}
	for slot_id: String in device_configs:
		var cfg: Dictionary = device_configs[slot_id]
		var dev_type := str(cfg.get("type", ""))
		if dev_type not in ["COYOTE_030", "OVC_1"]:
			continue
		var chans := []
		for ch in 2:
			chans.append({
				"enabled": bool(cfg.channels[ch].enabled),
				"strength": clampi(int(cfg.channels[ch].strength), 0, MAX_LIMIT),
				"cap": clampi(int(cfg.channels[ch].cap), 0, MAX_LIMIT),
				"waveform": String(cfg.channels[ch].waveform),
				"binding": String(cfg.channels[ch].binding),
				"follow": bool(cfg.channels[ch].follow),
				"random": bool(cfg.channels[ch].random),
				"rand_min": clampi(int(cfg.channels[ch].rand_min), 0, MAX_LIMIT),
			})
		out[slot_id] = {
			"type": dev_type,
			"ab_sync": bool(cfg.get("ab_sync", false)),
			"mode": int(cfg.mode),
			"duration_ms": clampi(int(cfg.duration_ms), MIN_DURATION_MS, MAX_DURATION_MS),
			"channels": chans,
		}
	return Options.store_option("device", "configs", out)


func allowed_modes(slot_id: String) -> Array:
	if not devices.has(slot_id):
		return []
	if str(devices[slot_id].type) in ["COYOTE_030", "OVC_1"]:
		return [Mode.EMPATHY, Mode.HIT]
	return []


func is_controllable(slot_id: String) -> bool:
	return not allowed_modes(slot_id).is_empty()


func is_hit_controllable(slot_id: String) -> bool:
	return is_controllable(slot_id)


func is_empathy_controllable(slot_id: String) -> bool:
	return is_controllable(slot_id)


func get_device_config(slot_id: String) -> Dictionary:
	if not devices.has(slot_id):
		return {}
	var dev_type := str(devices[slot_id].type)
	if dev_type not in ["COYOTE_030", "OVC_1"]:
		return {}
	if not device_configs.has(slot_id) or str(device_configs[slot_id].get("type", "")) != dev_type:
		device_configs[slot_id] = _default_config_for(dev_type)
	return device_configs[slot_id]


func set_editing_slot(slot_id: String) -> void:
	if editing_slot == slot_id or not devices.has(slot_id):
		return
	editing_slot = slot_id
	devices_changed.emit()


func set_device_enabled(slot_id: String, on: bool) -> void:
	var cfg := get_device_config(slot_id)
	if cfg.is_empty():
		return
	if on and (cfg.mode == Mode.NONE or not device_ready(slot_id)):
		return
	if cfg.enabled == on:
		return
	cfg.enabled = on
	if not on:
		_clear_device(slot_id)
	devices_changed.emit()


func set_device_mode(slot_id: String, next_mode: int) -> void:
	var cfg := get_device_config(slot_id)
	if cfg.is_empty():
		return
	if next_mode != Mode.NONE and not next_mode in allowed_modes(slot_id):
		return
	if cfg.mode == next_mode:
		return
	if cfg.mode != Mode.NONE:
		_clear_device(slot_id)
	if next_mode == Mode.NONE:
		cfg.enabled = false
	cfg.mode = next_mode
	save_settings()
	devices_changed.emit()


func set_hit_duration_ms(slot_id: String, ms: int) -> void:
	var cfg := get_device_config(slot_id)
	if cfg.is_empty():
		return
	var clamped := clampi(ms, MIN_DURATION_MS, MAX_DURATION_MS)
	if cfg.duration_ms == clamped:
		return
	cfg.duration_ms = clamped
	save_settings()


static func _mirror_a_to_b(cfg: Dictionary) -> void:
	cfg.channels[1] = cfg.channels[0].duplicate(true)


func set_ab_sync(slot_id: String, on: bool) -> void:
	var cfg := get_device_config(slot_id)
	if cfg.is_empty() or bool(cfg.get("ab_sync", false)) == on:
		return
	cfg.ab_sync = on
	if on:
		_mirror_a_to_b(cfg)
		_empathy_state.erase(slot_id + ":1")
		if not bool(cfg.channels[0].enabled):
			_clear_channel(slot_id, 1)
	save_settings()
	devices_changed.emit()


func set_channel_config(slot_id: String, ch: int, key: String, value: Variant) -> void:
	if ch not in [0, 1]:
		return
	var cfg := get_device_config(slot_id)
	if cfg.is_empty():
		return
	var synced := bool(cfg.get("ab_sync", false))
	if synced and ch == 1:
		return
	var row: Dictionary = cfg.channels[ch]
	match key:
		"enabled":
			row.enabled = bool(value)
			if not row.enabled:
				_clear_channel(slot_id, ch)
				_empathy_state.erase(slot_id + ":" + str(ch))
				if synced:
					_clear_channel(slot_id, 1)
					_empathy_state.erase(slot_id + ":1")
		"strength":
			row.strength = clampi(int(value), 0, MAX_LIMIT)
		"cap":
			row.cap = clampi(int(value), 0, MAX_LIMIT)
		"waveform":
			if cfg.type == "OVC_1":
				row.waveform = OvcWaves.find(StringName(str(value))).id
			else:
				row.waveform = CoyoteWaves.find(StringName(str(value))).id
		"binding":
			var prev_binding: StringName = row.binding
			row.binding = _valid_binding_id(str(value))
			_empathy_state.erase(slot_id + ":" + str(ch))
			if synced: _empathy_state.erase(slot_id + ":1")
			if row.binding == SHOCK_BINDING and prev_binding != SHOCK_BINDING:
				_clear_channel(slot_id, ch)
				if synced: _clear_channel(slot_id, 1)
		"follow":
			row.follow = bool(value)
			_empathy_state.erase(slot_id + ":" + str(ch))
			if synced: _empathy_state.erase(slot_id + ":1")
		"random":
			row.random = bool(value)
			_empathy_state.erase(slot_id + ":" + str(ch))
			if synced: _empathy_state.erase(slot_id + ":1")
		"rand_min":
			row.rand_min = clampi(int(value), 0, MAX_LIMIT)
			_empathy_state.erase(slot_id + ":" + str(ch))
			if synced: _empathy_state.erase(slot_id + ":1")
		_:
			return
	if synced:
		_mirror_a_to_b(cfg)
	save_settings()


func accept_page(page):
	if phase != IDLE or page != acknowledged or page >= SAFETY_PAGES:
		return false
	acknowledged += 1
	return true


func start():
	if phase != IDLE or acknowledged != SAFETY_PAGES:
		return false
	acknowledged = 0
	notice = ""
	last_op_error = ""
	if _connect_relay() != OK:
		reset("无法连接官方服务，请检查网络和系统日期。")
		return false
	phase = CONNECTING
	set_process(true)
	last_packet = Time.get_ticks_msec()
	deadline = last_packet + 15000
	return true


func _connect_relay() -> Error:
	connection = WebSocketPeer.new()
	connection.inbound_buffer_size = MAX_FRAME * 2
	connection.outbound_buffer_size = 16384
	connection.max_queued_packets = 32
	return connection.connect_to_url(RELAY, TLSOptions.client())


func reset(why = ""):
	var was_paired = phase == PAIRED
	if was_paired:
		_disarm_all()
	set_process(false)
	if connection != null:
		if connection.get_ready_state() == WebSocketPeer.STATE_OPEN:
			connection.close(1000)
		connection = null
	phase = IDLE
	acknowledged = 0
	local_id = ""
	peer_id = ""
	deadline = 0
	last_packet = 0
	next_ping = 0
	missed = 0
	devices.clear()
	editing_slot = ""
	last_status = 0
	_hit_last_ms.clear()
	_empathy_state.clear()
	last_op_error = ""
	output_active = false
	notice = why
	devices_changed.emit()
	if was_paired:
		pairing_changed.emit(false)


func _valid_id(s):
	if not s is String or s.length() < 1 or s.length() > 96:
		return false
	for i in s.length():
		var n = s.unicode_at(i)
		if not ((n >= 48 and n <= 57) or (n >= 65 and n <= 90) or (n >= 97 and n <= 122) or n == 45 or n == 95):
			return false
	return true


func qr_value():
	if phase != SCAN or not _valid_id(local_id):
		return ""
	return "https://dungeon-lab.cn/s/?v=1&action=socket&url=" + (RELAY + "?tid=" + local_id).uri_encode()


func _hello(id, now):
	if phase != CONNECTING or not _valid_id(id):
		reset("配对码无效，请确认使用 DG-LAB 4 后再试。")
		return
	local_id = id
	phase = SCAN
	deadline = now + SCAN_MS
	next_ping = now + 2000


func _joined(id):
	if phase == PAIRED and peer_id == id:
		return
	if phase != SCAN or not _valid_id(id) or id == local_id:
		reset("检测到重复或异常配对，连接已关闭。")
		return
	peer_id = id
	phase = PAIRED
	deadline = 0
	pairing_changed.emit(true)


func _deep_merge(base: Dictionary, patch: Dictionary) -> Dictionary:
	var out := base.duplicate(true)
	for key in patch:
		var val = patch[key]
		if val is Dictionary and out.get(key) is Dictionary:
			out[key] = _deep_merge(out[key], val)
		else:
			out[key] = val.duplicate(true) if val is Dictionary else val
	return out


func _valid_limit_value(v: Variant) -> int:
	if (v is int or v is float) and is_finite(v) and v >= 0:
		return int(v)
	return -1


# Partial slots.patch frames often omit unchanged limit fields; drop older cached
# values that are strictly below a newly reported higher limit so raising limits follows.
func _reconcile_channel_limits(in_ch: Dictionary, merged_ch: Dictionary, is_live: bool) -> void:
	var in_comfort = in_ch.get("comfortLimit")
	var comfort = merged_ch.get("comfortLimit")
	var has_comfort := comfort is Dictionary
	var in_int := _valid_limit_value(in_ch.get("intensityMax")) if in_ch.has("intensityMax") else -1
	var in_comf := _valid_limit_value(in_comfort.get("comfortMax")) if (in_comfort is Dictionary and in_comfort.has("comfortMax")) else -1
	var in_abs := _valid_limit_value(in_comfort.get("absoluteMax")) if (in_comfort is Dictionary and in_comfort.has("absoluteMax")) else -1
	if in_int >= 0 and has_comfort:
		if in_comf < 0 and comfort.has("comfortMax"):
			var old_c := _valid_limit_value(comfort.get("comfortMax"))
			if old_c >= 0 and old_c < in_int:
				comfort.erase("comfortMax")
		if in_abs < 0 and comfort.has("absoluteMax"):
			var old_a := _valid_limit_value(comfort.get("absoluteMax"))
			if old_a >= 0 and old_a < in_int:
				comfort.erase("absoluteMax")
	var warm_scale: float = float(merged_ch.get("warmUpScale", 1.0)) if (merged_ch.get("warmUpScale") is int or merged_ch.get("warmUpScale") is float) else 1.0
	var overheated: bool = has_comfort and comfort.get("overheat", false) == true
	var can_drop_int: bool = (not is_live) or (not overheated and warm_scale >= 0.999)
	if in_comf >= 0:
		if in_abs < 0 and has_comfort and comfort.has("absoluteMax"):
			var old_a := _valid_limit_value(comfort.get("absoluteMax"))
			if old_a >= 0 and old_a < in_comf:
				comfort.erase("absoluteMax")
		if in_int < 0 and can_drop_int and merged_ch.has("intensityMax"):
			var old_i := _valid_limit_value(merged_ch.get("intensityMax"))
			if old_i >= 0 and old_i < in_comf:
				merged_ch.erase("intensityMax")
	if in_abs >= 0:
		var is_complex: bool = has_comfort and str(comfort.get("mode", "")) == "complex"
		if in_comf < 0 and has_comfort and comfort.has("comfortMax") and ((not is_live) or (not is_complex)):
			var old_c := _valid_limit_value(comfort.get("comfortMax"))
			if old_c >= 0 and old_c < in_abs:
				comfort.erase("comfortMax")
		if in_int < 0 and can_drop_int and merged_ch.has("intensityMax"):
			var old_i := _valid_limit_value(merged_ch.get("intensityMax"))
			if old_i >= 0 and old_i < in_abs:
				merged_ch.erase("intensityMax")


func _sync_editing_slot() -> void:
	if not editing_slot.is_empty() and devices.has(editing_slot):
		return
	var first_ctrl := ""
	var first_any := ""
	for slot_id: String in devices:
		if first_any.is_empty():
			first_any = slot_id
		if is_controllable(slot_id):
			if devices[slot_id].confirmed == 1:
				editing_slot = slot_id
				return
			if first_ctrl.is_empty():
				first_ctrl = slot_id
	editing_slot = first_ctrl if not first_ctrl.is_empty() else first_any


func _update_slot(d, now, create):
	if not d is Dictionary:
		return
	var slot = d.get("slotId")
	if not slot is String or slot.is_empty() or slot.length() > 96:
		return
	if create or (devices.has(slot) and d.get("type",devices[slot].type) != devices[slot].type):
		if devices.has(slot):
			_disarm(slot)
		if devices.size() >= 16 and not devices.has(slot):
			return
		var dev_type := str(d.get("type", ""))
		var dev_name := str(d.get("name", ""))
		if dev_name.is_empty():
			dev_name = DEVICE_LABELS.get(dev_type, dev_type if not dev_type.is_empty() else slot)
		devices[slot] = {
			"slotId": slot,
			"name": dev_name,
			"type": dev_type,
			"a": -1,
			"b": -1,
			"confirmed": -1,
			"props": {},
			"slotState": {},
		}
	if not devices.has(slot):
		return
	var row: Dictionary = devices[slot]
	if d.get("type") is String and not str(d.type).is_empty():
		row.type = str(d.type)
	if d.get("name") is String and not str(d.name).is_empty():
		row.name = str(d.name)
	var props = d.get("props")
	var state = d.get("slotState")
	var was_confirmed: int = int(row.confirmed)
	var merged_props: Dictionary = _deep_merge(row.props, props) if props is Dictionary else row.props
	var merged_state: Dictionary = _deep_merge(row.slotState, state) if state is Dictionary else row.slotState
	# A negative report from either source overrides an older positive report.
	var connected = merged_props.get("connectState")
	var present = merged_state.get("hasDevice")
	var next_confirmed := -1
	if (merged_props.has("connectState") and connected != "connected") or (merged_state.has("hasDevice") and present != true):
		next_confirmed = 0
	elif connected == "connected" or present == true:
		next_confirmed = 1
	# On connect/disconnect transitions, clear stale cached channels before merging so only
	# limits explicitly sent in this frame remain (keeps offline limits readable while
	# ensuring reconnects still wait for fresh limits before live output).
	if (was_confirmed == 1 and next_confirmed == 0) or (was_confirmed == 0 and next_confirmed == 1):
		row.slotState.erase("channelA")
		row.slotState.erase("channelB")
	row.props = merged_props
	if props is Dictionary:
		for key in ["a", "b"]:
			var n = props.get("intensity" + key.to_upper())
			if (n is int or n is float) and n >= 0 and n <= MAX_LIMIT:
				row[key] = int(n)
		if row.type == "PANTHER_1":
			var p_int = props.get("intensity")
			if (p_int is int or p_int is float) and p_int >= 0 and p_int <= MAX_LIMIT:
				row.a = int(p_int)
	if state is Dictionary:
		row.slotState = _deep_merge(row.slotState, state)
		for ch_key in ["channelA", "channelB"]:
			var in_ch = state.get(ch_key)
			var merged_ch = row.slotState.get(ch_key)
			if in_ch is Dictionary and merged_ch is Dictionary:
				_reconcile_channel_limits(in_ch, merged_ch, next_confirmed == 1)
	row.confirmed = next_confirmed
	if next_confirmed == 0:
		row.a = -1
		row.b = -1
	if is_controllable(slot):
		var cfg := get_device_config(slot)
		if cfg.enabled:
			for ch in 2:
				if cfg.channels[ch].enabled and not channel_ready(slot,ch):
					_disarm(slot)
					break
	last_status = now
	_sync_editing_slot()


func _v4(f, now):
	var id = f.get("clientId", "")
	match f.get("type"):
		"hello":
			_hello(id, now)
		"client_attached":
			_joined(id)
		"client_disconnected", "error", "idle_timeout":
			reset(LOST)
		"pong":
			missed = 0
		"message":
			if phase != PAIRED or id != peer_id:
				return
			var d = f.get("data")
			if not d is Dictionary:
				return
			if d.get("t") == "resp":
				var err = d.get("error")
				if err is String and not err.is_empty():
					_disarm_all()
					devices_changed.emit()
					last_op_error = tr("指令错误：") + err
				return
			if d.get("t") != "ev":
				return
			var event = d.get("ev")
			if not event in ["devices.snapshot", "devices.patch", "slots.patch"]:
				return
			var rows = d.get(
				{"devices.snapshot": "devices", "devices.patch": "added", "slots.patch": "slots"}[event], []
			)
			if not rows is Array or rows.size() > 64:
				return
			if event == "devices.snapshot":
				_disarm_all()
				devices.clear()
				last_status = now
			elif event == "devices.patch":
				var gone = d.get("removed", [])
				if gone is Array and gone.size() <= 64:
					for slot in gone:
						if slot is String:
							_disarm(slot)
							devices.erase(slot)
			for row in rows:
				_update_slot(row, now, event != "slots.patch")
			_sync_editing_slot()
			devices_changed.emit()


func device_label(row: Dictionary) -> String:
	return DEVICE_LABELS.get(row.type, row.type if not str(row.type).is_empty() else "未知设备")


func device_power(slot_id: String) -> int:
	if not devices.has(slot_id):
		return -1
	var p = devices[slot_id].props.get("power")
	if (p is int or p is float) and p >= 0 and p <= 100:
		return int(p)
	return -1


func _channel_state(slot_id: String, ch: int) -> Dictionary:
	if not devices.has(slot_id):
		return {}
	var key := "channelA" if ch == 0 else "channelB"
	var st = devices[slot_id].slotState.get(key)
	return st if st is Dictionary else {}


func channel_limit_reported(slot_id: String, ch: int) -> int:
	var st := _channel_state(slot_id, ch)
	var comfort = st.get("comfortLimit", {})
	if not comfort is Dictionary:
		comfort = {}
	var is_live: bool = devices.has(slot_id) and int(devices[slot_id].confirmed) == 1
	var limit := -1
	var offline_fallback := -1
	for field in ["intensityMax", "comfortMax", "absoluteMax"]:
		var source: Dictionary = st if field == "intensityMax" else comfort
		if not source.has(field) or source[field] == null:
			continue
		var n = source[field]
		if not (n is int or n is float) or not is_finite(n) or n < 0:
			return -1
		var v := int(n)
		limit = mini(MAX_LIMIT if limit < 0 else limit, v)
		if field != "intensityMax" and v > 0:
			offline_fallback = mini(MAX_LIMIT if offline_fallback < 0 else offline_fallback, v)
	if not is_live and limit == 0 and offline_fallback > 0:
		return offline_fallback
	return limit


func channel_limit(slot_id: String, ch: int) -> int:
	return maxi(0,channel_limit_reported(slot_id,ch))


func device_ready(slot_id: String) -> bool:
	return phase == PAIRED and is_controllable(slot_id) and devices[slot_id].confirmed == 1


func channel_ready(slot_id: String, ch: int) -> bool:
	return device_ready(slot_id) and channel_limit(slot_id,ch) > 0 and not channel_muted(slot_id,ch) and not channel_overheat(slot_id,ch)


func channel_muted(slot_id: String, ch: int) -> bool:
	return _channel_state(slot_id, ch).get("isMuted", false) == true


func channel_overheat(slot_id: String, ch: int) -> bool:
	var comfort = _channel_state(slot_id, ch).get("comfortLimit")
	return comfort is Dictionary and comfort.get("overheat", false) == true


func _next_req_id() -> String:
	_req_counter += 1
	return "g" + str(_req_counter)


func _send_message(payload: Dictionary) -> bool:
	if phase != PAIRED or connection == null or peer_id.is_empty():
		return false
	if connection.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return false
	var text := JSON.stringify({"type": "message", "clientId": peer_id, "data": payload})
	if text.to_utf8_buffer().size() > MAX_FRAME:
		return false
	return connection.send_text(text) == OK


func _send_channel_pulse(slot_id: String, ch: int, intensity: int, duration_ms: int, frames: Array) -> bool:
	if not channel_ready(slot_id,ch): return false
	var cfg := get_device_config(slot_id)
	var row: Dictionary = cfg.channels[ch]
	if not cfg.enabled or not row.enabled or cfg.mode == Mode.NONE: return false
	var ceiling := int(row.strength if cfg.mode == Mode.HIT else row.cap)
	var safe_v := mini(intensity,mini(ceiling,channel_limit(slot_id,ch)))
	if safe_v <= 0 or frames.is_empty(): return false
	var dur := clampi(duration_ms, MIN_PULSE_MS, MAX_DURATION_MS)
	var ok_int := _send_message({
		"t": "req",
		"reqId": _next_req_id(),
		"m": "device.op",
		"data": {"s": slot_id, "t": 4, "c": ch, "p": 1, "d": dur, "v": safe_v, "im": true},
	})
	var ok_wave := ok_int and _send_message({
		"t": "req",
		"reqId": _next_req_id(),
		"m": "device.op",
		"data": {"s": slot_id, "t": 0, "c": ch, "p": 1, "d": dur, "v": frames, "im": true},
	})
	if not ok_wave:
		_disarm(slot_id)
		last_op_error = "指令发送失败，已关闭联动。"
		devices_changed.emit()
		return false
	output_active = true
	last_op_error = ""
	return true


static func _scaled_hit_strength(base_strength: int, damage: float, cap: int) -> int:
	if base_strength <= 0 or cap <= 0:
		return 0
	var ratio := clampf(damage / REF_DAMAGE, MIN_DAMAGE_SCALE, 1.0)
	return clampi(roundi(float(base_strength) * ratio), 1, cap)


static func _ovc_step(raw_value: float, cap: int) -> int:
	if cap <= 0 or raw_value <= 0.0:
		return 0
	if cap < 10:
		return clampi(roundi(raw_value), 1, cap)
	var stepped := roundi(raw_value / 10.0) * 10
	var max_step := floori(cap / 10.0) * 10
	return clampi(maxi(10, stepped), 10, max_step)


static func _resolve_toy_band(toy_bands: Dictionary, binding: StringName) -> int:
	if binding == &"strongest":
		var best := 0
		for v in toy_bands.values():
			best = maxi(best, int(v))
		return clampi(best, 0, 3)
	return clampi(int(toy_bands.get(String(binding), toy_bands.get(binding, 0))), 0, 3)


static func _step_for_type(dev_type: String, raw_value: float, cap: int) -> int:
	if cap <= 0 or raw_value <= 0.0:
		return 0
	if dev_type == "OVC_1":
		return _ovc_step(raw_value, cap)
	return clampi(roundi(raw_value), 1, cap)


static func _waves_for_type(dev_type: String, waveform_id: StringName) -> Array:
	if dev_type == "OVC_1":
		return OvcWaves.frames_of(waveform_id)
	return CoyoteWaves.frames_of(waveform_id)


func _roll_intensity(dev_type: String, lo_raw: int, hi_raw: int, cap: int) -> int:
	var hi := clampi(hi_raw, 0, cap)
	if hi <= 0:
		return 0
	var lo := clampi(lo_raw, 1, hi)
	var rolled := rng.randi_range(lo, hi) if hi > lo else hi
	return _step_for_type(dev_type, float(rolled), cap)


func trigger_hit(damage: float) -> bool:
	if phase != PAIRED or damage <= 0.0:
		return false
	var now := Time.get_ticks_msec()
	var any_sent := false
	for slot_id: String in devices:
		if not is_controllable(slot_id):
			continue
		var cfg := get_device_config(slot_id)
		if not cfg.enabled or cfg.mode != Mode.HIT:
			continue
		var dur := int(cfg.duration_ms)
		if now - int(_hit_last_ms.get(slot_id, -100000)) < dur:
			continue
		var dev_sent := false
		if bool(cfg.get("ab_sync", false)):
			var row: Dictionary = cfg.channels[0]
			if row.enabled:
				var cap_a := channel_limit(slot_id, 0)
				var hi := _scaled_hit_strength(int(row.strength), damage, cap_a)
				var shared_v := 0
				if bool(row.random):
					var lo := _scaled_hit_strength(mini(int(row.rand_min), int(row.strength)), damage, cap_a)
					shared_v = _roll_intensity(cfg.type, lo, hi, cap_a)
				else:
					shared_v = _step_for_type(cfg.type, float(hi), cap_a)
				if shared_v > 0:
					var frames := _waves_for_type(cfg.type, row.waveform)
					for ch in 2:
						var ch_cap := channel_limit(slot_id, ch)
						var ch_v := _step_for_type(cfg.type, float(mini(shared_v, ch_cap)), ch_cap)
						if ch_v > 0 and _send_channel_pulse(slot_id, ch, ch_v, dur, frames):
							dev_sent = true
		else:
			for ch in 2:
				var row: Dictionary = cfg.channels[ch]
				if not row.enabled:
					continue
				var cap := channel_limit(slot_id, ch)
				var hi := _scaled_hit_strength(int(row.strength), damage, cap)
				var strength := 0
				if bool(row.random):
					var lo := _scaled_hit_strength(mini(int(row.rand_min), int(row.strength)), damage, cap)
					strength = _roll_intensity(cfg.type, lo, hi, cap)
				else:
					strength = _step_for_type(cfg.type, float(hi), cap)
				if strength <= 0:
					continue
				if _send_channel_pulse(slot_id, ch, strength, dur, _waves_for_type(cfg.type, row.waveform)):
					dev_sent = true
		if dev_sent:
			_hit_last_ms[slot_id] = now
			any_sent = true
	return any_sent


static func shock_pulse_ms() -> int:
	return roundi(ShockCollar.FLASH_TIME * 1000.0)


func _compute_empathy_target(dev_type: String, row: Dictionary, band: int, eff_cap: int) -> int:
	var factor := float(MOTOR_LIGHT[band]) if bool(row.follow) else 1.0
	var raw_max := float(eff_cap) * factor
	if bool(row.random):
		var hi := _step_for_type(dev_type, raw_max, eff_cap)
		var raw_min := float(mini(int(row.rand_min), eff_cap)) * factor
		var lo := _step_for_type(dev_type, raw_min, eff_cap) if raw_min > 0.0 else 0
		return _roll_intensity(dev_type, lo, hi, eff_cap)
	return _step_for_type(dev_type, raw_max, eff_cap)


func trigger_shock(strength: int) -> bool:
	if not Options.shock_collar_enabled or phase != PAIRED or strength <= 0:
		return false
	var band := clampi(strength, 1, 3)
	var dur := shock_pulse_ms()
	var any_sent := false
	for slot_id: String in devices:
		if not is_controllable(slot_id):
			continue
		var cfg := get_device_config(slot_id)
		if not cfg.enabled or cfg.mode != Mode.EMPATHY:
			continue
		if bool(cfg.get("ab_sync", false)):
			var row: Dictionary = cfg.channels[0]
			if not row.enabled or row.binding != SHOCK_BINDING:
				continue
			var eff_cap := mini(int(row.cap), channel_limit(slot_id, 0))
			var shared_v := _compute_empathy_target(cfg.type, row, band, eff_cap)
			if shared_v <= 0:
				continue
			var frames := _waves_for_type(cfg.type, row.waveform)
			for ch in 2:
				var ch_cap := mini(int(row.cap), channel_limit(slot_id, ch))
				var ch_v := _step_for_type(cfg.type, float(mini(shared_v, ch_cap)), ch_cap)
				if ch_v > 0 and _send_channel_pulse(slot_id, ch, ch_v, dur, frames):
					any_sent = true
			continue
		for ch in 2:
			var row: Dictionary = cfg.channels[ch]
			if not row.enabled or row.binding != SHOCK_BINDING:
				continue
			var eff_cap := mini(int(row.cap), channel_limit(slot_id, ch))
			var target_v := _compute_empathy_target(cfg.type, row, band, eff_cap)
			if target_v > 0 and _send_channel_pulse(slot_id, ch, target_v, dur, _waves_for_type(cfg.type, row.waveform)):
				any_sent = true
	return any_sent


func sync_vibration(toy_bands: Dictionary) -> void:
	if phase != PAIRED:
		return
	var now := Time.get_ticks_msec()
	for slot_id: String in devices:
		if not is_controllable(slot_id):
			continue
		var cfg := get_device_config(slot_id)
		if not cfg.enabled or cfg.mode != Mode.EMPATHY:
			continue
		if bool(cfg.get("ab_sync", false)):
			var row: Dictionary = cfg.channels[0]
			if row.binding == SHOCK_BINDING:
				continue
			var key_a := slot_id + ":0"
			var key_b := slot_id + ":1"
			var prev: Dictionary = _empathy_state.get(key_a, {"band": 0, "v": 0, "ms": -100000})
			if not row.enabled:
				if prev.v > 0:
					_clear_device(slot_id)
				continue
			var band := _resolve_toy_band(toy_bands, row.binding)
			if band <= 0:
				if prev.v > 0:
					_clear_device(slot_id)
				continue
			var eff_cap := mini(int(row.cap), channel_limit(slot_id, 0))
			var band_changed: bool = band != int(prev.get("band", 0))
			var shared_v := int(prev.v)
			if band_changed or shared_v <= 0 or shared_v > eff_cap:
				shared_v = _compute_empathy_target(cfg.type, row, band, eff_cap)
			if shared_v <= 0:
				if prev.v > 0:
					_clear_device(slot_id)
				continue
			if band_changed or shared_v != int(prev.v) or now - int(prev.ms) >= EMPATHY_REFRESH_MS:
				var frames := _waves_for_type(cfg.type, row.waveform)
				var sent_any := false
				for ch in 2:
					var ch_cap := mini(int(row.cap), channel_limit(slot_id, ch))
					var ch_v := _step_for_type(cfg.type, float(mini(shared_v, ch_cap)), ch_cap)
					if ch_v <= 0 or channel_overheat(slot_id, ch):
						if _empathy_state.get(slot_id + ":" + str(ch), {}).get("v", 0) > 0:
							_clear_channel(slot_id, ch)
							_empathy_state.erase(slot_id + ":" + str(ch))
						continue
					if _send_channel_pulse(slot_id, ch, ch_v, EMPATHY_DURATION_MS, frames):
						_empathy_state[slot_id + ":" + str(ch)] = {"band": band, "v": ch_v, "ms": now}
						sent_any = true
				if sent_any:
					_empathy_state[key_a] = {"band": band, "v": shared_v, "ms": now}
			continue
		for ch in 2:
			var row: Dictionary = cfg.channels[ch]
			if row.binding == SHOCK_BINDING:
				continue
			var state_key := slot_id + ":" + str(ch)
			var prev: Dictionary = _empathy_state.get(state_key, {"band": 0, "v": 0, "ms": -100000})
			if not row.enabled:
				if prev.v > 0:
					_clear_channel(slot_id, ch)
					_empathy_state.erase(state_key)
				continue
			var band := _resolve_toy_band(toy_bands, row.binding)
			if band <= 0:
				if prev.v > 0:
					_clear_channel(slot_id, ch)
					_empathy_state.erase(state_key)
				continue
			var eff_cap := mini(int(row.cap), channel_limit(slot_id, ch))
			var band_changed: bool = band != int(prev.get("band", 0))
			var target_v := int(prev.v)
			if band_changed or target_v <= 0 or target_v > eff_cap:
				target_v = _compute_empathy_target(cfg.type, row, band, eff_cap)
			if target_v <= 0 or channel_overheat(slot_id, ch):
				if prev.v > 0:
					_clear_channel(slot_id, ch)
					_empathy_state.erase(state_key)
				continue
			if band_changed or target_v != int(prev.v) or now - int(prev.ms) >= EMPATHY_REFRESH_MS:
				if _send_channel_pulse(slot_id, ch, target_v, EMPATHY_DURATION_MS, _waves_for_type(cfg.type, row.waveform)):
					_empathy_state[state_key] = {"band": band, "v": target_v, "ms": now}


func send_test_pulse(slot_id: String, ch: int) -> bool:
	if ch not in [0, 1] or phase != PAIRED or not is_controllable(slot_id):
		return false
	var cfg := get_device_config(slot_id)
	if not cfg.enabled or cfg.mode == Mode.NONE:
		return false
	var row: Dictionary = cfg.channels[ch]
	var cap := channel_limit(slot_id, ch)
	var base_v := clampi(int(row.strength), 0, cap) if cfg.mode == Mode.HIT else mini(int(row.cap), cap)
	var target_v := _step_for_type(cfg.type, float(base_v), cap)
	var frames := _waves_for_type(cfg.type, row.waveform)
	if bool(cfg.get("ab_sync", false)) and ch == 0:
		var ok_any := false
		for target_ch in 2:
			var ch_cap := channel_limit(slot_id, target_ch)
			var ch_v := _step_for_type(cfg.type, float(mini(target_v, ch_cap)), ch_cap)
			if _send_channel_pulse(slot_id, target_ch, ch_v, TEST_DURATION_MS, frames):
				ok_any = true
		return ok_any
	return _send_channel_pulse(slot_id, ch, target_v, TEST_DURATION_MS, frames)


func _clear_channel(slot_id: String, ch: int) -> void:
	if phase != PAIRED or slot_id.is_empty() or not devices.has(slot_id):
		return
	_send_message({"t": "req", "reqId": _next_req_id(), "m": "device.op.clear", "data": {"s": slot_id, "c": ch}})
	_send_message({
		"t": "req",
		"reqId": _next_req_id(),
		"m": "device.op",
		"data": {"s": slot_id, "t": 7, "c": ch, "p": 1, "v": 0},
	})


func _clear_device(slot_id: String) -> void:
	_hit_last_ms.erase(slot_id)
	_empathy_state.erase(slot_id + ":0")
	_empathy_state.erase(slot_id + ":1")
	if phase != PAIRED or slot_id.is_empty() or not devices.has(slot_id):
		return
	_send_message({"t": "req", "reqId": _next_req_id(), "m": "device.op.clear", "data": {"s": slot_id}})
	for ch in 2:
		_send_message({
			"t": "req",
			"reqId": _next_req_id(),
			"m": "device.op",
			"data": {"s": slot_id, "t": 7, "c": ch, "p": 1, "v": 0},
		})


func _send_clear_all() -> void:
	_send_message({"t": "req", "reqId": _next_req_id(), "m": "device.op.clear"})
	for slot_id: String in devices:
		if is_controllable(slot_id):
			for ch in 2:
				_send_message({
					"t": "req",
					"reqId": _next_req_id(),
					"m": "device.op",
					"data": {"s": slot_id, "t": 7, "c": ch, "p": 1, "v": 0},
				})


func _disarm(slot_id: String) -> void:
	if device_configs.has(slot_id) and device_configs[slot_id].enabled:
		device_configs[slot_id].enabled = false
		_clear_device(slot_id)


func _disarm_all(force_clear := false) -> void:
	for cfg: Dictionary in device_configs.values():
		cfg.enabled = false
	if output_active or (force_clear and phase == PAIRED):
		_send_clear_all()
	_hit_last_ms.clear()
	_empathy_state.clear()
	output_active = false


func stop_output() -> void:
	_disarm_all(true)
	devices_changed.emit()


func receive_frame(raw, now):
	if phase == IDLE or raw.size() > MAX_FRAME:
		return
	var parsed = JSON.new()
	if parsed.parse(raw.get_string_from_utf8()) != OK:
		return
	var f = parsed.data
	if not f is Dictionary or not f.get("type") is String:
		return
	last_packet = now
	_v4(f, now)


func expired(now):
	if phase == SCAN and now >= deadline:
		reset("二维码已过期，请重新阅读提示后连接。")
	elif phase == CONNECTING and now >= deadline:
		reset("连接超时，请检查网络和时间。请确认使用 DG-LAB 4 后再试。")
	elif phase in [SCAN, PAIRED] and now >= next_ping and missed >= 3:
		reset(LOST)
	return phase == IDLE


func poll(now):
	if phase == IDLE or expired(now) or connection == null:
		return
	connection.poll()
	var ready = connection.get_ready_state()
	if ready == WebSocketPeer.STATE_CONNECTING:
		return
	if ready != WebSocketPeer.STATE_OPEN:
		reset("连接失败，请检查网络和系统时间。" if phase == CONNECTING else LOST)
		return
	for i in mini(connection.get_available_packet_count(), 12):
		var packet = connection.get_packet()
		if connection.was_string_packet():
			receive_frame(packet, now)
		if phase == IDLE:
			return
	if phase in [SCAN, PAIRED] and now >= next_ping:
		if connection.send_text('{"type":"ping"}') != OK:
			reset(LOST)
			return
		missed += 1
		next_ping = now + 2000


func summary():
	if phase != PAIRED:
		return ""
	if devices.is_empty():
		return "App 未上报设备" if last_status else "等待 App 上报设备状态"
	var active = 0
	for row in devices.values():
		if row.confirmed == 1:
			active += 1
	if devices.size() > 1:
		return tr("已上报设备 %d 台，已确认连接 %d 台") % [devices.size(), active]
	var d = devices.values()[0]
	if d.confirmed == 0:
		return "设备未连接，请检查 App 和蓝牙"
	var label = tr("设备已连接" if active else "设备连接请在 App 内确认")
	if d.a >= 0 and d.b >= 0:
		label += tr("    当前  A %d  /  B %d") % [d.a, d.b]
	return label
