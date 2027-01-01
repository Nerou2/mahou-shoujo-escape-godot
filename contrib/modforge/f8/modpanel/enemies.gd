extends Node

const Mode := preload("res://modpanel/availability.gd")
const Bridge := preload("res://modpanel/actor_bridge.gd")
const Encounter := preload("res://factory/patrol_encounter.gd")
const Patrol := Encounter.Patrol
const Turret := Encounter.Turret
const TYPES := ["巡逻无人机", "拘束盒", "精英无人机", "精英拘束盒", "铁男", "拘束具炮台"]
const STATES := ["巡逻", "追击", "返回", "押送", "调查", "拾取", "搜索"]

var host
var _enabled := false
var _stage: Encounter
var _idle: Label
var _body: VBoxContainer
var _list: ItemList
var _count: Label
var _details: Label
var _remove: Button
var _normal: CheckBox
var _freeze: CheckBox
var _ignore: CheckBox
var _backup: CheckButton
var _vanish: CheckButton
var _selected := 0
var _refresh_left := 0.0

func setup(panel, body: VBoxContainer) -> void:
	if not Mode.allows_tools(): return
	host = panel
	_idle = host.label(body, "进入工厂后可查看和调整敌人。")
	_body = VBoxContainer.new()
	body.add_child(_body)
	_body.hide()
	var section = host.section(_body, "敌人行动")
	var line = host.row(section)
	var group := ButtonGroup.new()
	_normal = _behavior_button(line, group, "正常", "normal", "按原版规则巡逻、追击和攻击。")
	_freeze = _behavior_button(line, group, "暂停巡逻", "freeze", "敌人留在原地，仍可攻击范围内的主角。")
	_ignore = _behavior_button(line, group, "忽视主角", "ignore", "敌人照常巡逻，不会因发现主角而报警、追击或攻击。环境警报仍有效。")
	_normal.set_pressed_no_signal(true)
	_count = host.label(line, "")
	host.label(section, "暂停巡逻时敌人仍能原地攻击。忽视主角时敌人照常巡逻，机关警报仍然有效。")
	line = host.row(section)
	_backup = CheckButton.new()
	_backup.text = "关闭自动增援"
	_backup.tooltip_text = "停止警报增援、警戒升档增派、呼叫新拘束盒和铁男自动出场。现有敌人仍能行动。"
	_backup.toggled.connect(_set_backup)
	line.add_child(_backup)
	_vanish = CheckButton.new()
	_vanish.text = "击败后消失"
	_vanish.tooltip_text = "只影响开启后生命归零的敌人。短暂击倒不算，掉落和奖励照常结算。"
	_vanish.toggled.connect(_set_vanish)
	line.add_child(_vanish)
	host.label(line, "读档或新开局后默认关闭，可手动开启或载入方案。")
	section = host.section(_body, "生成敌人")
	line = host.row(section)
	for index in TYPES.size():
		host.button(line, TYPES[index], _spawn.bind(index))
	host.label(section, "移动敌人从附近的巡逻路线出发。炮台使用最近的空炮位。铁男同时只能有一名。")
	section = host.section(_body, "本局敌人")
	_list = ItemList.new()
	_list.custom_minimum_size.y = 200
	_list.item_selected.connect(_select)
	section.add_child(_list)
	line = host.row(section)
	_details = host.label(line, "")
	_details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_remove = host.button(line, "删除所选敌人", _delete)
	_remove.tooltip_text = "移除敌人并保留它携带的物品，不结算击败奖励。"
	host.register_action("enemies.freeze", "暂停或恢复巡逻", _toggle.bind(_freeze))
	host.register_action("enemies.ignore", "切换忽视主角", _toggle.bind(_ignore))
	host.register_action("enemies.backup", "关闭或恢复自动增援", _toggle.bind(_backup))
	set_enabled(true)

func _behavior_button(line: Control, group: ButtonGroup, title: String, choice: String, description: String) -> CheckBox:
	var button := CheckBox.new()
	button.text = title
	button.button_group = group
	button.tooltip_text = description
	button.toggled.connect(_behavior_changed.bind(choice,description))
	line.add_child(button)
	return button

func _behavior_changed(value: bool, choice: String, description: String) -> void:
	if not value or not _active(): return
	_stage.mod_set_behavior(choice)
	host.note(description)
	_refresh()

func _toggle(control: BaseButton) -> void:
	if not _active(): return
	if control.button_group and control.button_pressed: _normal.button_pressed = true
	else: control.button_pressed = not control.button_pressed

func set_enabled(value: bool) -> void:
	_enabled = value and Mode.allows_tools()
	if not _enabled: _detach()

func _exit_tree() -> void:
	_detach()

func _detach() -> void:
	if is_instance_valid(_stage):
		_clear_vanish()
		_stage.mod_set_behavior("normal")
		_resume_backup()
		_stage.mod_options.erase("iron_removed")
	_stage = null
	if is_instance_valid(_freeze): _freeze.set_pressed_no_signal(false)
	if is_instance_valid(_ignore): _ignore.set_pressed_no_signal(false)
	if is_instance_valid(_normal): _normal.set_pressed_no_signal(true)
	if is_instance_valid(_backup): _backup.set_pressed_no_signal(false)
	if is_instance_valid(_vanish): _vanish.set_pressed_no_signal(false)
	if is_instance_valid(_list): _list.clear()
	_selected = 0
	_refresh_left = 0.0

func _find() -> Encounter:
	if not _enabled: return null
	var api = Bridge.for_panel(host)
	var game: Node = api.stage() if api else null
	if game == null or game.is_queued_for_deletion(): return null
	var encounter := game.get_node_or_null("PatrolEncounter") as Encounter
	return encounter if encounter and encounter._factory_shift and not encounter.is_queued_for_deletion() else null

func _active() -> bool:
	var current := _find()
	if current and _stage == current: return true
	host.note("请进入工厂后再操作。")
	return false

func tick(delta: float, shown: bool) -> void:
	var current := _find()
	if not is_instance_valid(_stage) or current != _stage:
		if _stage != null or current != null or _selected or _freeze.button_pressed or _ignore.button_pressed or _backup.button_pressed or _vanish.button_pressed: _detach()
		_stage = current
	if not shown:
		_refresh_left = 0.0
		return
	_idle.visible = current == null
	_body.visible = current != null
	if not current: return
	_refresh_left -= delta
	if _refresh_left <= 0.0: _refresh()

func _clear_vanish() -> void:
	if _stage.mod_defeated_changed.is_connected(_refresh):
		_stage.mod_defeated_changed.disconnect(_refresh)
	if _stage.mod_option("vanish"): _stage.mod_restore_defeated()

func _set_vanish(value: bool) -> void:
	if not _active():
		_vanish.set_pressed_no_signal(false)
		return
	if value:
		_stage.mod_options.vanish = true
		if not _stage.mod_defeated_changed.is_connected(_refresh):
			_stage.mod_defeated_changed.connect(_refresh)
	else:
		_clear_vanish()
	_refresh()
	host.note("本局新击败的敌人将消失。" if value else "已恢复原版停机和维修规则。")

func _set_backup(value: bool) -> void:
	if not _active(): return
	if value:
		_stage.mod_options.no_backup = true
	else:
		_resume_backup()
	host.note("已关闭自动增援。现有敌人仍会响应警报。" if value else "已恢复自动增援。")

func _resume_backup() -> void:
	_stage.mod_options.erase("no_backup")
	if _stage.mod_options.erase("roster_deferred") and _stage.is_inside_tree() and not _stage.is_queued_for_deletion() and _stage.get_parent() == host.game():
		_stage._update_roster()

func _spawn(index: int) -> void:
	if not _active(): return
	var unit: Patrol
	if index == 5:
		unit = _mount()
		if not unit: return
	else:
		var boss := index == 4
		if boss and is_instance_valid(_stage.iron_unit):
			host.note("铁男已被击败，关闭「击败后消失」可查看。" if _stage.iron_unit.defeated_hidden() else "本局已有铁男，请先删除现有单位。")
			return
		var kind := Patrol.Kind.BOX if boss or index % 2 == 1 else Patrol.Kind.DRONE
		var entry := _stage._entry_point(kind, -1, Rect2())
		if entry.x < 0:
			host.note("当前地图没有可用的巡逻路线。")
			return
		unit = _stage._create_unit(kind, boss)
		unit.assign_circuit(_stage._posts[entry.x].points, entry.y)
		if boss: _stage.mod_options.erase("iron_removed")
		if index in [2,3]: unit.make_elite(_stage.alert.tier)
		if _stage._carrier: _stage._carrier.add_collision_exception_with(unit)
	_stage.mod_roster = true
	_selected = unit.get_instance_id()
	_refresh()
	_list.ensure_current_is_visible()
	host.note("已生成%s，距离角色 %.1f 米。" % [unit.title, _distance(unit)])

func _sites() -> void:
	if _stage._mount_sites.is_empty():
		_stage._mount_sites = _stage._legacy_sites()
		_stage.mount_indices.assign(range(_stage.saved_turrets().size() - _stage.iron_mounts.size()))

func _mount() -> Patrol:
	_sites()
	var best := -1
	var distance := INF
	for i in mini(_stage._mount_sites.size(), Turret.SITE_COUNT):
		if i in _stage.mount_indices: continue
		var d := _stage.actor.global_position.distance_squared_to(_stage._mount_sites[i])
		if d < distance:
			best = i
			distance = d
	if best == -1 or _stage.mount_indices.size() >= Turret.BASE_COUNT + 3:
		host.note("当前地图没有空炮位，存档最多支持七台固定炮台。")
		return null
	_stage.mount_indices.append(best)
	var unit: Patrol = _stage._mount_turret(_stage._mount_sites[best])
	unit.apply_alert(_stage.alert.tier)
	_stage._sync_patrols()
	return unit

func _select(index: int) -> void:
	_selected = _list.get_item_metadata(index)
	_refresh()

func _distance(unit: Patrol) -> float:
	return unit.global_position.distance_to(_stage.actor.global_position) / Patrol.UNITS_PER_METRE

func _status(unit: Patrol) -> String:
	if unit.health <= 0: return "已停机"
	if unit.down_left > 0.0: return "眩晕"
	if _stage.on_assignment(unit): return _stage.assignment_label(unit)
	if unit.kind == Patrol.Kind.TURRET: return "锁定" if unit.is_locked() else "待命"
	if _freeze.button_pressed: return "原地警戒" if unit.mode == Patrol.Mode.CHASE else "驻留"
	return STATES[unit.mode]

func _refresh() -> void:
	_refresh_left = 0.25
	var units := _stage.saved_enemies().filter(func(unit): return not unit.defeated_hidden())
	var found := false
	var live := 0
	while _list.item_count > units.size(): _list.remove_item(_list.item_count - 1)
	for i in units.size():
		var unit: Patrol = units[i]
		if unit.health > 0: live += 1
		var role := "增援" if unit.reinforcement else ("后备" if unit in _stage._reserve else "")
		var row := "%02d　%s　%s　生命 %d / %d　距角色 %.1f 米　%s" % [i+1, unit.title, _status(unit), unit.health, unit.max_health, _distance(unit), role]
		if i >= _list.item_count: _list.add_item(row)
		else: _list.set_item_text(i, row)
		_list.set_item_metadata(i, unit.get_instance_id())
		if unit.get_instance_id() == _selected:
			found = true
			if not _list.is_selected(i): _list.select(i)
			_details.text = "%s　坐标 (%d, %d)　携带物品 %d 件" % [unit.title, unit.global_position.x, unit.global_position.y, unit.cargo.size()]
	_count.text = "共 %d 台　正常 %d 台　停机 %d 台" % [units.size(), live, units.size() - live]
	_remove.disabled = not found
	if not found:
		_selected = 0
		_list.deselect_all()
		_details.text = "请选择要删除的敌人。" if units.size() else "本局暂无敌人。"

func _delete() -> void:
	if not _active(): return
	var target: Patrol
	for unit: Patrol in _stage.saved_enemies():
		if unit.defeated_hidden(): continue
		if unit.get_instance_id() == _selected:
			target = unit
			break
	if not target:
		_refresh()
		host.note("所选敌人已经离场。")
		return
	if target.has_meta(&"scene_id"):
		host.note("请在详细地图的场景编辑中删除自建炮台。")
		return
	var title := target.title
	if target == _stage._carrier or _stage.on_assignment(target):
		_stage.interrupt_custody(target)
	if target.kind == Patrol.Kind.TURRET:
		if target in _stage.iron_mounts:
			_stage.iron_mounts.erase(target)
		else:
			_sites()
			_stage.mount_indices.remove_at(_stage.saved_turrets().find(target))
		_stage.turrets.erase(target)
		_stage._sync_patrols()
		_stage.queue_redraw()
	if target.iron:
		_stage.clear_iron_turrets()
		target.release()
		_stage.iron_unit = null
		_stage.mod_options.iron_removed = true
		_stage.support.fighters.clear()
		_stage.support.delays.clear()
		_stage.support.grace = 0.0
	target.disengage()
	_stage.support.fighters.erase(target)
	# 前两个后备岗位按种类发放不同的密码卡。缺岗后，同类后备依次前移。
	var vacancy := _stage._reserve.find(target)
	if vacancy >= 0:
		_stage._reserve.remove_at(vacancy)
		while vacancy < _stage._reserve.size():
			var unit: Patrol = _stage._reserve[vacancy]
			if unit.kind != _stage.Routes.EXTRA[vacancy][0]:
				_stage._reserve.remove_at(vacancy)
			else:
				vacancy += 1
	if not target.is_queued_for_deletion():
		if not target.cargo.is_empty(): _stage.cargo_released.emit(target)
		_stage.security.retire(target)
	_stage.mod_roster = true
	_selected = 0
	_refresh()
	host.note("已删除%s。" % title)
