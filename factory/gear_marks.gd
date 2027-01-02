extends Control

const Binding := preload("res://player/restraint.gd")
const Style := preload("res://factory/interface_finish.gd")
const Kind := Binding.Kind
const Atlas := preload("res://factory/art/commands/gear_marks.svg")
enum Mark { BELT, ROPE, CUFFS, COLLAR, GAG, MASK, ZIP, SLEEVE, SHOE, TAPE, RING, EGG, HARNESS, STRAP, SHOULDER, CLOTH, TURN, BODY, HEAD, TORSO, LEGS, HEART, SHOCK, HYPNO }
const ByKind := {
	Kind.K9_FRONT: Mark.SLEEVE, Kind.K9_HIND: Mark.LEGS, Kind.K9_TAIL: Mark.EGG,
	Kind.BELT:Mark.BELT, Kind.FINE_BELT:Mark.STRAP, Kind.REINFORCEMENT_BELT:Mark.BELT,
	Kind.ROPE:Mark.ROPE, Kind.FINE_ROPE:Mark.ROPE, Kind.UPPER_ROPE:Mark.ROPE, Kind.CROTCH_ROPE:Mark.ROPE,
	Kind.HANDCUFFS:Mark.CUFFS, Kind.FINGER_CUFFS:Mark.CUFFS, Kind.TOE_CUFFS:Mark.CUFFS,
	Kind.SHORT_ANKLE_SHACKLES:Mark.CUFFS, Kind.ANKLE_SHACKLES:Mark.CUFFS, Kind.ANKLE_STOCKS:Mark.CUFFS, Kind.LEATHER_ANKLE_CUFFS:Mark.CUFFS,
	Kind.COLLAR:Mark.COLLAR, Kind.BELL_COLLAR:Mark.COLLAR, Kind.BALL_GAG:Mark.GAG, Kind.HARNESS_GAG:Mark.GAG, Kind.BIT_GAG:Mark.GAG,
	Kind.HARNESS_BIT:Mark.GAG, Kind.HARNESS_PLUG:Mark.GAG, Kind.HARNESS_OPENER:Mark.GAG,
	Kind.SHOCK_COLLAR:Mark.SHOCK,
	Kind.MOUTH_PLUG:Mark.GAG, Kind.PLUG_CORE:Mark.GAG, Kind.CLOTH_WAD:Mark.CLOTH, Kind.MUZZLE:Mark.GAG, Kind.X_GAG:Mark.CLOTH, Kind.OPENER:Mark.GAG, Kind.CLOTH_GAG:Mark.CLOTH, Kind.HYPNO_VISOR:Mark.HYPNO, Kind.BLINDFOLD:Mark.MASK, Kind.LATEX_SUIT_II:Mark.HARNESS, Kind.LATEX_SUIT:Mark.ZIP,
	Kind.JACKET:Mark.SLEEVE, Kind.JACKET_BAND:Mark.SHOULDER, Kind.ARMBINDER:Mark.SLEEVE, Kind.REINFORCED_ARMBINDER:Mark.SLEEVE, Kind.PRAYER_ARMBINDER:Mark.SLEEVE, Kind.PRAYER_BAG:Mark.SLEEVE, Kind.SHOULDER_STRAP:Mark.SHOULDER,
	Kind.HIGH_HEELS:Mark.SHOE, Kind.TAPE_SEPARATE:Mark.TAPE, Kind.TAPE_TOGETHER:Mark.TAPE,
	Kind.BELL_RING:Mark.RING, Kind.VIBRATION_RING:Mark.RING, Kind.TENSION_RING:Mark.RING, Kind.ANAL_HOOK:Mark.EGG, Kind.BEADS:Mark.EGG, Kind.INSERT_WAND:Mark.EGG, Kind.CLASSIC_INSERT:Mark.EGG, Kind.WAND:Mark.EGG, Kind.VIBRATION_EGG:Mark.EGG,
	Kind.CROTCH_BELT:Mark.HARNESS, Kind.CHASTITY_BELT:Mark.HARNESS, Kind.GARTER:Mark.STRAP,
}
static var _marks: Dictionary[int, AtlasTexture] = {}

static func texture(mark: Mark) -> AtlasTexture:
	if not _marks.has(mark):
		var edge := Atlas.get_width() / 6.0
		var icon := AtlasTexture.new()
		icon.atlas = Atlas
		icon.region = Rect2(mark % 6 * edge, floorf(mark / 6.0) * edge, edge, edge)
		if mark == Mark.HYPNO:
			icon.atlas = preload("res://mods/hypnosis/icons/seal.svg")
			icon.region = Rect2(Vector2.ZERO, icon.atlas.get_size())
		if mark == Mark.SHOCK:
			icon.atlas = preload("res://factory/art/commands/shock_collar.svg")
			icon.region = Rect2(Vector2.ZERO, icon.atlas.get_size())
		icon.filter_clip = true
		_marks[mark] = icon
	return _marks[mark]

var level := 0
var locked := false
var cover: Texture2D

func display(rank: int, has_lock: bool, covering: Texture2D = null, cover_name := "") -> void:
	level = rank
	locked = has_lock
	cover = covering
	var facts := PackedStringArray([tr("%d 级") % level if level else tr("无等级")])
	if cover: facts.append(tr(cover_name))
	if locked: facts.append(tr("已锁"))
	tooltip_text = " · ".join(facts)
	accessibility_name = tooltip_text
	custom_minimum_size = Vector2((54 if level else 16) + 24 * (int(locked) + int(cover != null)),22)
	queue_redraw()

static func diamonds(canvas: CanvasItem, center: Vector2, rank: int) -> void:
	for i in Binding.MAX_LEVEL:
		var at := center + Vector2((i - (Binding.MAX_LEVEL - 1) * 0.5) * 10,0)
		var color := Style.Gold if i < rank else Style.Edge
		canvas.draw_colored_polygon(PackedVector2Array([at+Vector2(-4,0),at+Vector2(0,-5),at+Vector2(4,0),at+Vector2(0,5)]),color)

func _draw() -> void:
	var mid := roundf(size.y * .5)
	var x := size.x
	if locked:
		draw_texture_rect(Style.LockIcon,Rect2(x-20,mid-10,20,20),false,Style.Gold)
		x -= 24
	if cover:
		draw_texture_rect(cover,Rect2(x-20,mid-10,20,20),false)
		draw_line(Vector2(x-18,mid+8),Vector2(x-2,mid-8),Style.Midnight,4,true)
		draw_line(Vector2(x-18,mid+8),Vector2(x-2,mid-8),Style.Quiet,2,true)
		x -= 24
	if level:
		diamonds(self,Vector2(x-27,mid),level)
	else:
		draw_line(Vector2(x-14,mid),Vector2(x-2,mid),Style.Quiet,2)
