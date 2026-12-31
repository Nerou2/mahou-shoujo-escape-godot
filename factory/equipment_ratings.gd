extends Control

const Binding := preload("res://player/restraint.gd")
const Method := Binding.Method
const Art := preload("res://factory/talent_art.gd")
const Night := preload("res://factory/night_ui.gd")
const Mint := Color("#68e5aa")
const Unlit := Color("#37445f")
const Caption := Color("#bfcae6")
const Pitch := 25
const MaxCapacity := Binding.Motor.CAPACITY_PER_LEVEL * 4 * 2
var rows := {}
var percent := -1

func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	visible = false

static func _rank(value: float, edges: Array) -> int:
	if value <= 0: return 0
	for i in edges.size():
		if value <= edges[i]: return i + 1
	return 5

# Compare initial work at equal attributes. Fit gates are temporary.
static func _difficulty(item: Binding, method: int) -> int:
	if not item.allows(method, 0, false): return -1
	var effort := item.base_effort(0) if method == Method.STRUGGLE else item.slip_stroke_effort(0)
	return _rank(item.initial_for(method) / effort, [16, 28, 42, 58])

func present(item: Binding, live := false) -> void:
	rows.clear()
	percent = -1
	if item:
		if item.motor or item.shock:
			if live:
				refresh_charge(item)
			else:
				var capacity := item.motor.capacity if item.motor else item.shock.capacity
				rows["电池容量"] = clampi(ceili(5.0 * capacity / MaxCapacity), 0, 5)
		if item.motor:
			rows["震动快感"] = _rank(item.vibration_base(), [0.10, 0.15, 0.25, 0.40])
		if item.motor or item.pull_base() > 0:
			rows["牵扯快感"] = _rank(item.pull_base(), [0.10, 0.15, 0.20, 0.50])
		if not item.trait_of("accessory") or item.trait_of("pull_out"):
			rows["挣扎难度"] = _difficulty(item, Method.STRUGGLE)
			rows["滑脱难度"] = _difficulty(item, Method.SLIP)
		elif item.kind == Binding.Kind.GARTER:
			rows["收纳格数"] = 2
	visible = not rows.is_empty()
	custom_minimum_size = Vector2(226, Pitch * rows.size() + 6)
	queue_redraw()

func refresh_charge(item: Binding) -> void:
	var ratio := item.motor.charge / item.motor.capacity if item.motor else item.shock.charge / item.shock.capacity
	if item.motor and item.motor.overdrive: ratio = 1.0
	var next := clampi(ceili(ratio * 100.0), 0, 100)
	if next == percent: return
	percent = next
	rows["剩余电量"] = ceili(percent / 20.0)
	queue_redraw()

static func draw_scale(canvas: CanvasItem, label: String, filled: int, center: Vector2, width: int) -> Color:
	var step := width / 5.0
	var left := center - Vector2(width * 0.5, 0)
	if label in ["电池容量", "剩余电量"]:
		canvas.draw_rect(Rect2(left + Vector2(-1.5,-8.5),Vector2(width+4,17)),Caption,false,1.0)
		canvas.draw_rect(Rect2(left + Vector2(width+3,-4),Vector2(3,7)),Caption)
		for i in 5:
			canvas.draw_rect(Rect2(left + Vector2(1+step*i,-6),Vector2(step-2,11)), Mint if i < filled else Unlit)
		return Mint
	if label == "收纳格数":
		for i in filled:
			var slot := Rect2(center + Vector2((i - (filled - 1) * 0.5) * 21 - 7,-7),Vector2(14,14))
			canvas.draw_rect(slot, Night.Gold, false, 2.0)
		return Night.Gold
	var tint := Night.Gold if label in ["挣扎难度", "滑脱难度"] else Night.Violet
	for i in 5:
		var point := center + Vector2((i-2) * minf(step, 25.0),0)
		Art.diamond(canvas,point,7,tint if i < filled else Color("#566382"),i < filled)
	return tint

func _draw() -> void:
	var font := get_theme_default_font()
	var y := 3
	var width := clampi(int((size.x - 142) / 5), 16, 32) * 5
	var x := floori(size.x - width - 62)
	for label: String in rows:
		var filled: int = rows[label]
		var caption := tr(label)
		var points := preload("res://factory/key_bindings.gd").fit_key(font,caption,x-2,16)
		draw_string(font, Vector2(0,y+18), caption, HORIZONTAL_ALIGNMENT_LEFT, x-2, points, Caption)
		var value := tr("不可用")
		var tint := Caption
		if filled >= 0:
			tint = draw_scale(self,label,filled,Vector2(roundf(x + width * 0.5 + 3),y+13),width)
			match label:
				"剩余电量": value = "%d%%" % percent
				"收纳格数": value = tr("%d 格") % filled
				_: value = "%d/5" % filled
		draw_string(font, Vector2(size.x-61,y+18), value, HORIZONTAL_ALIGNMENT_RIGHT, 60, 15, tint if filled > 0 else Caption)
		y += Pitch
