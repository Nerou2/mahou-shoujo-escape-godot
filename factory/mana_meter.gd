extends "res://factory/vital_meter.gd"

const Actor := preload("res://player/player.gd")
const Pointer := preload("res://factory/art/mana_pointer.svg")
var limit := HSlider.new()
var actor: Actor
var reserve_ratio := 0.0

func _ready() -> void:
	for update in [limit.focus_entered, limit.focus_exited, limit.mouse_entered, limit.mouse_exited]:
		update.connect(queue_redraw)
	limit.step = 1
	limit.scrollable = false
	limit.accessibility_name = "储存魔力回补上限"
	limit.tooltip_text = "拖动指针设置回补上限"
	limit.mouse_default_cursor_shape = Control.CURSOR_HSIZE
	for style in ["slider", "grabber_area", "grabber_area_highlight"]:
		limit.add_theme_stylebox_override(style, StyleBoxEmpty.new())
	for icon in ["grabber", "grabber_highlight"]:
		limit.add_theme_icon_override(icon, Pointer)
	add_child(limit)
	limit.anchor_right = 1.0
	limit.offset_left = GAUGE_LEFT - Pointer.get_width() * 0.5
	limit.offset_right = Pointer.get_width() * 0.5
	var center := roundf(GAUGE_TOP + GAUGE_HEIGHT * .5)
	limit.offset_top = center - 10
	limit.offset_bottom = center + 10

func bind(player: Actor) -> void:
	actor = player
	limit.max_value = actor.mana_limit
	limit.value_changed.connect(actor.set_mana_refill_limit)
	actor.mana_changed.connect(_show_current)
	actor.mana_storage_changed.connect(_show_storage)
	_show_current(0.0)
	_show_storage()

func _show_current(_delta: float) -> void:
	display(actor.mana, actor.mana_limit)

func _show_storage() -> void:
	limit.max_value = actor.mana_limit
	limit.set_value_no_signal(actor.mana_refill_limit)
	reserve_ratio = actor.mana_stored / actor.mana_storage_capacity if actor.mana_storage_capacity > 0 else 0.0
	limit.accessibility_description = "储存 %d / %d，回补上限 %d" % [floori(actor.mana_stored + 0.000001), actor.mana_storage_capacity, roundi(actor.mana_refill_limit)]
	queue_redraw()

func _draw() -> void:
	super()
	var rail := Rect2(GAUGE_LEFT, GAUGE_TOP + GAUGE_HEIGHT + 4, size.x-GAUGE_LEFT, 3)
	draw_rect(rail, Color("#454b67"))
	if reserve_ratio > 0.0:
		draw_rect(Rect2(rail.position, Vector2(rail.size.x * reserve_ratio, rail.size.y)), Color("#7eafdf"))
