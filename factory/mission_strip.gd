extends Control

const Night := preload("res://factory/night_ui.gd")
const Style := preload("res://factory/interface_finish.gd")
const Progress := preload("res://player/escape_progress.gd")
const Gate := preload("res://factory/access_door.gd")
const Fixture := preload("res://search_fixture.gd")
const Paper := preload("res://items/paper.svg")
var objective := ""
var cargo: Progress.Cargo
var exit: Gate
var vault: Fixture
var inventory: Progress.Inventory
var _open := false
var _check_seconds := 0
var _paused := false
var _goal_flash := 0.0
var _cargo_flash := 0.0
var _delta_count := 0
var _goal_tween: Tween
var _cargo_tween: Tween

func bind(bag: Progress.Inventory, gate: Gate, map: Control, exit_safe: Fixture) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(map.size.x, 72)
	inventory = bag
	exit = gate
	vault = exit_safe
	if vault: vault.item_taken.connect(_update_goal.unbind(1))
	inventory.changed.connect(_update_cargo)
	_update_cargo()

func _update_cargo() -> void:
	var previous := cargo
	cargo = Progress.Cargo.new(inventory, exit.access_code)
	if previous and previous.count != cargo.count and is_visible_in_tree():
		_delta_count = cargo.count-previous.count
		if _cargo_tween: _cargo_tween.kill()
		_cargo_tween = create_tween()
		_cargo_tween.tween_method(func(t: float):
			_cargo_flash = t
			queue_redraw(),1.0,0.0,.86).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_update_goal()

func _process(_delta: float) -> void:
	var cleared := exit.enemy_access or exit.phase != Gate.Phase.SECURED
	var seconds := ceili(exit.verification_left)
	if cleared != _open or seconds != _check_seconds or _paused != exit.verification_paused:
		_open = cleared
		_check_seconds = seconds
		_paused = exit.verification_paused
		_update_goal()

func _update_goal() -> void:
	var previous := objective
	if _open:
		objective = "从大门撤离"
	elif _check_seconds:
		objective = "回到大门继续核验" if _paused else "等待大门核验"
	elif cargo.held_card:
		objective = "到大门刷卡"
	elif cargo.thigh_card:
		objective = "从大腿根取出钥匙卡"
	elif cargo.stored_card:
		objective = "从背包取出钥匙卡"
	elif vault and vault.loot.any(func(item): return item.has_key(exit.access_code)):
		objective = "打开监控室保险柜"
	else:
		objective = "找到基地大门钥匙卡"
	if previous and previous!=objective and is_visible_in_tree():
		if _goal_tween: _goal_tween.kill()
		_goal_tween = create_tween()
		_goal_tween.tween_method(func(t: float):
			_goal_flash = t
			queue_redraw(),1.0,0.0,.58)
	_refresh_text()

func _refresh_text() -> void:
	accessibility_name = tr("主任务　%s。次要任务　收集资料，已持有 %d 份。") % [tr(objective), cargo.count]
	queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and cargo: _refresh_text()

func _draw() -> void:
	var font := get_theme_default_font()
	Night.wash(self, Rect2(Vector2.ZERO, size), Color("#2c2843fa"),Color("#12162df4"))
	Night.line(self,Vector2(4,0),Vector2(size.x-2,0),Style.Gold)
	draw_rect(Rect2(0,0,2,36), Style.Gold)
	draw_rect(Rect2(0,36,2,36), Style.Mint)
	if _goal_flash>0:
		Night.wash(self,Rect2(2,1,size.x-2,34),Color(Style.Gold,.28*_goal_flash),Color(Style.Gold,0))
		Style.spark(self,Vector2(19,18),7+12*(1-_goal_flash),Color(Style.Gold,_goal_flash))
	if _open:
		draw_polyline(PackedVector2Array([Vector2(10,18),Vector2(16,24),Vector2(29,11)]),Style.Mint,3,true)
	else:
		Style.draw_key(self,Vector2(14,23),5,-.63,Style.Gold)
	var goal := tr(objective)
	if _check_seconds and not _paused: goal += tr(" %d 秒") % _check_seconds
	var points := preload("res://factory/key_bindings.gd").fit_key(font,goal,size.x-44,18)
	draw_string(font,Vector2(36,25),goal,HORIZONTAL_ALIGNMENT_LEFT,-1,points,Style.Gold)
	draw_line(Vector2(12,36),Vector2(size.x-10,36),Style.Rim)
	if _cargo_flash>0:
		var tone := Style.Mint if _delta_count>0 else Color("#ff998c")
		Night.wash(self,Rect2(2,37,size.x-2,34),Color(tone,0),Color(tone,.24*_cargo_flash))
		draw_string(font,Vector2(81,56+6*_cargo_flash),"%+d" % _delta_count,HORIZONTAL_ALIGNMENT_RIGHT,65,17,Color(tone,_cargo_flash))
	draw_texture_rect(Paper,Rect2(10,43,22,22),false)
	draw_string(font,Vector2(36,60),tr("资料"),HORIZONTAL_ALIGNMENT_LEFT,-1,17,Style.Print)
	draw_string(font,Vector2(110,60),str(cargo.count),HORIZONTAL_ALIGNMENT_RIGHT,size.x-122,18,Style.Mint)
