extends RefCounted

const GROUPS := ["actor", "actor_effects", "access", "struggle", "enemies", "rules", "world"]
const PREFS := {"motion":"actor.movement.", "rates":"actor.rate.", "combat":"actor.combat.",
	"effects":"actor_effects.", "access":"access.", "struggle":"struggle."}
var host
var _names: Array[LineEdit] = []
var _save: Array[Button] = []
var _load: Array[Button] = []
var _enemy_names: Array[LineEdit] = []
var _enemy_save: Array[Button] = []
var _enemy_load: Array[Button] = []

func setup(panel, body: VBoxContainer) -> void:
	host = panel
	var card: VBoxContainer = host.section(body, "玩法方案")
	host.label(card, "在对局内保存或载入三套独立方案。包含各页玩法开关、倍率和本局规则，不保存物品、临时加点或界面偏好。")
	for i in 3:
		var row: HBoxContainer = host.row(card)
		host.label(row, "方案 %d" % (i + 1))
		var field := LineEdit.new()
		field.max_length = 20
		field.placeholder_text = "名称（最多 20 字）"
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(field)
		_names.append(field)
		_save.append(host.button(row, "保存", _store.bind(i)))
		_load.append(host.button(row, "载入", _restore.bind(i)))
		_refresh(i)
	if host._modules.has("enemies"): _setup_enemy_slots(host._modules.enemies._body)

func _setup_enemy_slots(body: VBoxContainer) -> void:
	var card: VBoxContainer = host.section(body, "敌人规则方案")
	body.move_child(card.get_parent(), 1)
	host.label(card, "与面板设置共用三栏。这里只保存或载入行动模式、自动增援和击败后消失，不改变其他页，也不记录本局敌人名单。")
	for i in 3:
		var row: HBoxContainer = host.row(card)
		host.label(row, "方案 %d" % (i + 1))
		var field := LineEdit.new()
		field.max_length = 20
		field.placeholder_text = "名称（最多 20 字）"
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(field)
		_enemy_names.append(field)
		_enemy_save.append(host.button(row, "保存敌人规则", _store_enemies.bind(i)))
		_enemy_load.append(host.button(row, "载入敌人规则", _restore_enemies.bind(i)))
		_refresh(i)

func _read_enemy_rules(snap: Dictionary) -> void:
	var e = host._modules.enemies
	snap.enemy = 1 if e._freeze.button_pressed else (2 if e._ignore.button_pressed else 0)
	snap.backup = e._backup.button_pressed
	snap.vanish = e._vanish.button_pressed

func _apply_enemy_rules(snap: Dictionary) -> void:
	var e = host._modules.enemies
	e._backup.button_pressed = snap.backup
	e._vanish.button_pressed = snap.vanish
	var behavior: Button = [e._normal,e._freeze,e._ignore][clampi(snap.enemy,0,2)]
	behavior.button_pressed = true

func _store_enemies(i: int) -> void:
	var e = host.module("enemies")
	if not e or not e._active(): return
	var snap := _data(i).duplicate(true)
	if snap.is_empty(): snap.enemy_only = true
	if snap.get("enemy_only", false):
		snap.name = _enemy_names[i].text.strip_edges()
		if snap.name.is_empty(): snap.name = "敌人方案 %d" % (i + 1)
	elif snap.get("enabled") is Dictionary:
		snap.enabled.enemies = true
	else:
		host.note("该栏数据不完整，请在面板设置中重新保存。")
		return
	_read_enemy_rules(snap)
	host.save_pref("gameplay.slot%d" % i, snap)
	host._flush()
	_refresh(i)
	host.note("已保存「%s」的敌人规则。" % snap.name)

func _restore_enemies(i: int) -> void:
	var e = host.module("enemies")
	if not e or not e._active(): return
	var snap := _data(i)
	if not snap.has_all(["enemy","backup","vanish","name"]):
		host.note("该栏没有敌人规则。")
		return
	_apply_enemy_rules(snap)
	host.note("仅载入了「%s」的敌人规则。" % snap.name)

func _data(i: int) -> Dictionary:
	return host.pref("gameplay.slot%d" % i, {})

func _refresh(i: int) -> void:
	var snap := _data(i)
	_names[i].text = snap.get("name", "")
	_load[i].disabled = snap.is_empty()
	_load[i].text = "载入敌人规则" if snap.get("enemy_only", false) else "载入"
	_save[i].text = "保存" if snap.is_empty() else "覆盖保存"
	if i >= _enemy_names.size(): return
	_enemy_names[i].text = snap.get("name", "")
	_enemy_names[i].editable = snap.is_empty() or snap.get("enemy_only", false)
	_enemy_names[i].tooltip_text = "" if _enemy_names[i].editable else "请在面板设置中修改完整方案的名称"
	_enemy_load[i].disabled = not snap.has_all(["enemy","backup","vanish","name"])
	_enemy_save[i].text = "保存敌人规则" if snap.is_empty() else "更新敌人规则"

func _ready() -> bool:
	var scene: Node = host.game()
	if not scene or not scene.has_node("Player/BodyParts") or scene.escaped:
		host.note("请进入对局后操作玩法方案。")
		return false
	for key in GROUPS:
		if not host._modules.has(key):
			host.note("缺少功能页，请重新启动 MOD。")
			return false
		if host._enabled[key]: host._modules[key].tick(0.0, false)
	return true

func _groups() -> Dictionary:
	var m: Dictionary = host._modules
	return {"motion":m.actor._movement_inputs, "rates":m.actor._rate_inputs, "combat":m.actor._combat_inputs,
		"effects":m.actor_effects._options, "access":m.access._toggles, "struggle":m.struggle._controls}

func _store(i: int) -> void:
	if not _ready(): return
	var m: Dictionary = host._modules
	var r = m.rules
	var snap := {"name":_names[i].text.strip_edges(), "enabled":{}, "options":{}, "locks":{},
		"drain":m.access._drain.value, "pockets":m.world._extra_pockets.value, "speed":1.0,
		"map_enemies":m.world._mini_enemies.button_pressed,
		"family":r._family.selected, "lock":r._lock.button_pressed, "interval":0.0,
		"custody":r._custody.selected, "delta":r._delta.value, "custom":r._custom.button_pressed, "orders":{}}
	if snap.name.is_empty(): snap.name = "方案 %d" % (i + 1)
	_read_enemy_rules(snap)
	for key in GROUPS: snap.enabled[key] = host._enabled[key]
	if m.actor._session():
		snap.speed = m.actor._read("speed")
		for key in m.actor._entries: snap.locks[key] = m.actor._locks.has(key)
	if is_instance_valid(r._stage): snap.interval = r._stage.mod_options.get("interval", 0.0)
	for key in r._choices: snap.orders[key] = r._choices[key].selected
	var groups := _groups()
	for section in groups:
		var values := {}
		for key in groups[section]:
			var control = groups[section][key]
			values[key] = control.value if control is Range else control.button_pressed
		snap.options[section] = values
	snap.options.access.retain = m.access._manual_retain
	host.save_pref("gameplay.slot%d" % i, snap)
	host._flush()
	_refresh(i)
	host.note("已保存玩法方案「%s」。" % snap.name)

func _restore(i: int) -> void:
	var snap := _data(i)
	if snap.get("enemy_only", false):
		if not host.module("enemies"):
			host.note("请先启用敌人控制页。")
			return
		_restore_enemies(i)
		return
	if not _ready(): return
	if not snap.has_all(["enabled","options","orders","name","locks"]) or not snap.enabled.has_all(GROUPS):
		host.note("该栏没有完整的方案。")
		return
	var m: Dictionary = host._modules
	var actor = host.game().player
	var capacity: int = actor.Inventory.pocket_capacity(actor.build.points.z) + (int(snap.pockets) if snap.enabled.world else 0)
	var reason: String = actor.inventory.pocket_resize_block(capacity)
	if not reason.is_empty():
		host.note(reason)
		return
	for key in GROUPS:
		var module = m[key]
		if key == "world": module._extra_pockets.set_value_no_signal(snap.pockets)
		var enabled: bool = snap.enabled[key]
		if host._enabled[key] != enabled:
			module.set_enabled(enabled)
			host._enabled[key] = enabled
			host.save_pref("enabled." + key, enabled)
		if enabled: module.tick(0.0, false)
	host.save_pref("world.extra_pockets", int(snap.pockets))
	if snap.enabled.world: m.world._pockets_changed(int(snap.pockets))
	m.world._mini_enemies.button_pressed = snap.map_enemies
	host.save_pref("world.mini_enemies", snap.map_enemies)
	var groups := _groups()
	if snap.enabled.access: m.access._toggles.pickup.button_pressed = false
	for section in groups:
		var values: Dictionary = snap.options.get(section, {})
		if section == "struggle":
			values = values.merged({"pull_zone_distance":1.0,"pull_rest_distance":1.0})
		for key in groups[section]:
			if not values.has(key): continue
			var control = groups[section][key]
			if control is Range: control.value = values[key]
			elif section != "access" or key != "retain": control.button_pressed = values[key]
			# 停用页的信号不会写入配置，重新启用时仍需恢复方案所选的数值。
			host.save_pref(PREFS[section] + String(key), values[key])
	m.access._manual_retain = snap.options.access.get("retain", false)
	host.save_pref("access.retain", m.access._manual_retain)
	m.access._drain.value = snap.drain
	host.save_pref("access.drain_rate", snap.drain)
	m.access.set_enabled(snap.enabled.access)
	if m.actor._session():
		m.actor._apply("speed", snap.speed)
		for key in m.actor._entries:
			m.actor._entries[key].hold.button_pressed = snap.locks.get(key, false)
	if snap.enabled.enemies: _apply_enemy_rules(snap)
	var r = m.rules
	if snap.enabled.rules and is_instance_valid(r._stage):
		r._set_family(snap.family)
		r._lock.button_pressed = snap.lock
		if snap.interval > 0.0:
			r._interval.value = snap.interval
			r._set_interval()
		elif r._stage.mod_options.has("interval"): r._reset_interval()
		r._custody.select(snap.custody)
		r._delta.value = snap.delta
		r._set_custody(snap.custody)
		for key in r._choices:
			var option: OptionButton = r._choices[key]
			option.select(clampi(snap.orders.get(key,0), 0, option.item_count - 1))
		r._custom.set_pressed_no_signal(snap.custom)
		r._set_custom(snap.custom)
	host._show_page("manage")
	host.note("已载入玩法方案「%s」。" % snap.name)
