extends Node

signal changed

const BuildMode := preload("res://factory/build_mode.gd")
const Options := preload("res://factory/display_options.gd")
const Groups := {
	"移动": {
		&"move_north":"向上", &"move_south":"向下", &"move_west":"向左", &"move_east":"向右",
		&"sprint":"加速", &"switch_gait":"切换步态", &"toggle_reverse":"后退",
		&"posture_stand":"站立", &"posture_crouch":"蹲下", &"posture_sit":"坐下", &"posture_lie":"仰躺",
	},
	"交互": {
		&"interact":"交互", &"interrupt":"打断行动", &"mouth_nudge":"用口拨动", &"cycle_pickup":"切换拾取目标",
		&"cycle_item_slot":"切换道具栏", &"transfer_item":"道具换位", &"discard_item":"丢弃道具",
		&"use_remote":"使用道具", &"inspect_body":"部位详情", &"map":"地图", &"map_marker":"地图标记", &"history":"事件记录",
		&"restart":"结算后再来一局",
	},
	"战斗": {
		&"punch":"近身打 / 波动拳", &"kick":"飞踢", &"cast_bolt":"魔法弹",
		&"cast_perception":"感知术", &"cycle_findings":"切换感知目标", &"miracle":"变身 / 星光终幕",
	},
	"法术栏": {
		&"spell_1":"法术栏 1", &"spell_2":"法术栏 2", &"spell_3":"法术栏 3", &"spell_4":"法术栏 4",
		&"spell_5":"法术栏 5", &"spell_6":"法术栏 6", &"spell_7":"法术栏 7", &"spell_8":"法术栏 8",
		&"spell_9":"法术栏 9", &"spell_10":"法术栏 10", &"spell_11":"法术栏 11",
	},
	"小游戏": {
		&"trial_pause":"暂停小游戏", &"pick_hit":"撬锁确认", &"arm_struggle":"机械臂挣扎", &"retry":"重试挣扎", &"reveal":"显示挂钩",
	},
}
const SpellKeys := [KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6,KEY_7,KEY_8,KEY_9,KEY_0,KEY_MINUS]
# Negative codes distinguish mouse buttons from physical keyboard keys.
const MarkerButtons := {-MOUSE_BUTTON_MIDDLE:"鼠标中键", -MOUSE_BUTTON_XBUTTON1:"鼠标侧键 1", -MOUSE_BUTTON_XBUTTON2:"鼠标侧键 2"}
const Extra := {&"transfer_item":KEY_NONE, &"miracle":KEY_T, &"map_marker":-MOUSE_BUTTON_MIDDLE, &"interrupt":KEY_X, &"map":KEY_M, &"history":KEY_H, &"restart":KEY_R, &"trial_pause":KEY_P, &"pick_hit":KEY_SPACE, &"arm_struggle":KEY_SPACE, &"retry":KEY_R, &"reveal":KEY_V}
const Movement := [&"move_west",&"move_east",&"move_north",&"move_south"]
# Shared with the expanded map. These shortcuts only compete with its toggle.
const MapCommands := {
	KEY_HOME:&"player", KEY_END:&"tracked", KEY_BACKSPACE:&"clear",
	KEY_PAGEUP:&"previous", KEY_PAGEDOWN:&"next",
	KEY_EQUAL:&"zoom_in", KEY_KP_ADD:&"zoom_in", KEY_MINUS:&"zoom_out", KEY_KP_SUBTRACT:&"zoom_out",
	KEY_0:&"reset_zoom", KEY_KP_0:&"reset_zoom",
}
const FallKeys := [KEY_A,KEY_D,KEY_W,KEY_S]
# Only simultaneous controls compete. The field and modal trials share R and V by default.
const Field := 1
const Struggle := 2
const Pick := 4
const Hook := 8
const Results := 16
const Contexts := {
	&"restart":Results,
	&"move_west":Field|Struggle|Hook, &"move_east":Field|Struggle|Hook,
	&"move_north":Field|Hook, &"move_south":Field|Hook,
	&"posture_stand":Field|Hook, &"posture_crouch":Field|Hook,
	&"trial_pause":Struggle|Pick, &"pick_hit":Pick, &"retry":Struggle, &"reveal":Hook,
}
static var defaults := {}
static var labels := {}
static var bindings := {}
static var spell_codes: Array = []

func _enter_tree() -> void:
	for group: Dictionary in Groups.values():
		labels.merge(group)
	if not BuildMode.allows_tools(): labels.erase(&"reveal")
	for action: StringName in labels:
		if action in Extra:
			defaults[action] = Extra[action]
		elif action in Groups["法术栏"]:
			defaults[action] = SpellKeys[Groups["法术栏"].keys().find(action)]
		else:
			defaults[action] = ProjectSettings.get_setting("input/" + action).events[0].physical_keycode
	reload_keys()

func reload_keys() -> void:
	var config := ConfigFile.new()
	config.load(Options.settings_path)
	var saved = config.get_value("keyboard", "bindings", {})
	var layout := defaults.duplicate()
	if saved is Dictionary:
		for action in layout:
			var code = saved.get(String(action))
			if code is int and allowed(code, action):
				layout[action] = code
	# Preserve all unrelated bindings from layouts saved before map key validation.
	if layout[&"map"] in MapCommands:
		for candidate in [Extra[&"map"]] + range(KEY_A, KEY_Z + 1) + range(KEY_1, KEY_9 + 1) + range(KEY_F1, KEY_F12 + 1):
			if conflict(layout, &"map", candidate) == &"":
				layout[&"map"] = candidate
				break
	# New field shortcuts must not displace existing custom bindings.
	for action in [&"interrupt", &"arm_struggle", &"miracle"]:
		if saved is Dictionary and saved.has(String(action)): continue
		for code in [Extra[action]] + range(KEY_A, KEY_Z + 1) + range(KEY_F1, KEY_F12 + 1):
			if conflict(layout, action, code) == &"":
				layout[action] = code
				break
	_apply(layout if valid(layout) else defaults)

static func allowed(code: int, action: StringName = &"") -> bool:
	if code == KEY_NONE: return action == &"transfer_item"
	if action == &"map_marker":
		if code in MarkerButtons: return true
		if code in MapCommands: return false
	# Arrows are the fixed secondary movement bindings. Menu navigation stays available.
	return code > 0 and code < KEY_UNKNOWN and not OS.get_keycode_string(code).is_empty() and code not in [
		KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN,
		KEY_CTRL, KEY_ALT, KEY_META, KEY_CAPSLOCK, KEY_NUMLOCK, KEY_SCROLLLOCK, KEY_PRINT,
	]

static func conflict(layout: Dictionary, action: StringName, code: int) -> StringName:
	for other in layout:
		if other != action and layout[other] == code and (Contexts.get(action,Field) & Contexts.get(other,Field)):
			return other
	return &""

static func valid(layout: Dictionary) -> bool:
	if layout.size() != defaults.size() or layout.get(&"map") in MapCommands: return false
	for action in defaults:
		if not layout.get(action) is int or not allowed(layout[action], action) or conflict(layout, action, layout[action]) != &"":
			return false
	return true

func save_layout(layout: Dictionary) -> bool:
	if not valid(layout): return false
	var overrides := {}
	for action in layout:
		if layout[action] != defaults[action]:
			overrides[String(action)] = layout[action]
	var saved := Options.store_option("keyboard", "bindings", overrides)
	_apply(layout)
	return saved

func _apply(layout: Dictionary) -> void:
	for action in layout:
		if not InputMap.has_action(action): continue
		# Replace only the primary keyboard event. Keep arrow keys, dead zones and gamepad bindings.
		var events: Array = ProjectSettings.get_setting("input/" + action).events
		InputMap.action_erase_events(action)
		if layout[action] != KEY_NONE:
			var primary := InputEventKey.new()
			primary.physical_keycode = layout[action]
			InputMap.action_add_event(action, primary)
		for i in events.size():
			if i == 0 and events[i] is InputEventKey: continue
			InputMap.action_add_event(action,events[i])
	bindings = layout.duplicate()
	spell_codes.clear()
	for action in Groups["法术栏"]: spell_codes.append(bindings[action])
	changed.emit()

static func code_of(event: InputEventKey) -> Key:
	return event.physical_keycode if event.physical_keycode else event.keycode

static func matches(event: InputEventKey, action: StringName) -> bool:
	return code_of(event) != KEY_NONE and code_of(event) == bindings.get(action)

static func key_name(code: int) -> String:
	if code == KEY_NONE: return "未绑定"
	if code in MarkerButtons: return MarkerButtons[code]
	if code >= KEY_EXCLAM and code <= KEY_ASCIITILDE: return String.chr(code)
	match code:
		KEY_KP_ADD: return "Num+"
		KEY_KP_SUBTRACT: return "Num−"
		KEY_KP_MULTIPLY: return "Num×"
		KEY_KP_DIVIDE: return "Num/"
		KEY_KP_PERIOD: return "Num."
		KEY_SPACE: return "空格"
		KEY_SHIFT: return "Shift"
		KEY_TAB: return "Tab"
		KEY_PAGEUP: return "PgUp"
		KEY_PAGEDOWN: return "PgDn"
		KEY_BACKSPACE: return "退格"
		KEY_DELETE: return "Del"
		KEY_INSERT: return "Ins"
	return OS.get_keycode_string(code).replace("Kp ", "Num")

static func fit_key(font: Font, text: String, width: float, points: int) -> int:
	var span := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
	if span <= width: return points
	points = maxi(1, floori(points * width / span))
	while points > 1 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x > width:
		points -= 1
	return points

static func label(action: StringName) -> String:
	return "" if bindings[action] == KEY_NONE else key_name(bindings[action])

static func fall_code(event: InputEventKey) -> int:
	for i in Movement.size():
		if matches(event,Movement[i]) or event.is_action(Movement[i]):
			return FallKeys[i]
	return 0

static func fall_label(code: int) -> String:
	return label(Movement[FallKeys.find(code)])

