extends Control

const WhiteCloth := preload("res://factory/white_cloth.gd")
const FaceRegion := Rect2(130, 32, 438, 438)
const BodyFont := preload("res://factory/art/fonts/body.otf")
const Print := preload("res://factory/art/fonts/display.otf")
const Accents := [Color("#94e5da"), Color("#ccbcff"), Color("#ffbbd1"), Color("#ff93ae")]
const SpellAccent := Color("#c6bcff")
const Talents := preload("res://player/talent_build.gd")
static var SpellCues: Array = [&"chant"] + Talents.SPELLS.filter(func(spell): return spell.voice).map(func(spell): return spell.voice)

var words: String
var speech: String
var tier := 0
var voice_cue: StringName
var muffled := false
var age := 0.0
var delay := 0.0
var lifetime := 2.6
var rise := 0.0
var face: Array[Texture2D] = []
var compact := false
var accent: Color
var spoken: Label
var thought: Label
var timing := PackedFloat32Array()
var spoken_count := 0
var emphasis := false
var magic := false
var immediate := false
var face_size: float
var margin: float

static func _static_init() -> void:
	SpellCues.make_read_only()

func compose(layers: Array[Texture2D], small: bool, max_width: float) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	compact = small
	face = layers
	face_size = 36.0 if small else 54.0
	margin = face_size + (15.0 if small else 21.0)
	magic = StringName(String(voice_cue).trim_suffix("_muffled")) in SpellCues
	accent = SpellAccent if magic else Accents[tier]
	var sound := tr(speech)
	var inner := ""
	if speech.contains("（"):
		var split := maxi(sound.find("（"), sound.find("("))
		if split >= 0:
			inner = sound.substr(split + 1).trim_suffix("）").trim_suffix(")")
			sound = sound.left(split).strip_edges()
			# Random thoughts are composed at runtime and have separate translation keys.
			if not inner.is_empty() and tr(speech) == speech:
				sound = tr(sound)
				inner = tr(inner)
	emphasis = sound.ends_with("！") or sound.ends_with("!")
	var points := 17 if small else 22
	var secondary := 14 if small else 17
	var available := max_width - margin - 16.0
	var required := Print.get_string_size(sound, HORIZONTAL_ALIGNMENT_LEFT, -1, points).x
	if inner:
		required = maxf(required, BodyFont.get_string_size(inner,HORIZONTAL_ALIGNMENT_LEFT,-1,secondary).x + 14.0)
	var width := clampf(ceilf(required) + 5.0, 75.0 if small else 100.0, available)
	# Balance long thoughts across two lines rather than stranding the final word.
	if required > available and required < available * 1.65 and inner:
		width = maxf(width * 0.78, ceilf(required * 0.58))
	spoken = _label(sound, Print, points, Color("#fff8ee"), width)
	spoken_count = sound.length()
	_schedule(sound, 0.04)
	var height := spoken.size.y
	if inner:
		thought = _label(inner, BodyFont, secondary, Color("#d5c8f5"), width - 14.0)
		height += thought.size.y + 1.0
		_schedule(inner, timing[-1] + 0.13 if not timing.is_empty() else 0.0)
	size = Vector2(width + margin + 16, maxf(face_size + 12, height + 14))
	spoken.position = Vector2(margin, floorf((size.y - height) * 0.5) - 1)
	if thought:
		thought.position = Vector2(margin + 14, spoken.position.y + spoken.size.y + 1)
	lifetime = maxf(lifetime, timing[-1] + 1.95) if not timing.is_empty() else lifetime
	accessibility_description = sound + ("\n" + inner if inner else "")

func _label(text: String, font: Font, points: int, color: Color, width: float) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", points)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("line_spacing", 0)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Shape the whole line once. Revealing a character must never move earlier text.
	label.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.text = text
	add_child(label)
	label.size = Vector2(width, 0)
	label.size.y = label.get_minimum_size().y
	return label

func _schedule(text: String, start: float) -> void:
	var t := start
	for ch in text:
		timing.append(t)
		t += 0.094 if ch in "…，、。" else (0.027 if emphasis else 0.043)

func animate(corner: Vector2, older: bool) -> void:
	var elapsed := maxf(0.0, age - delay)
	var enter := 1.0 if immediate or older else 1.0 - pow(1.0 - minf(elapsed / 0.22, 1.0), 3.0)
	var leave := smoothstep(lifetime - 0.36, lifetime, age)
	var offset := Vector2(0, 7) if compact else Vector2(-15, 5)
	var origin := corner - size - Vector2(0, rise + 7)
	if compact:
		origin.x = (corner.x - size.x) * 0.5
	var beat := sin(PI * clampf(age / 0.21, 0, 1))
	if emphasis and not older:
		origin.y -= beat * 3.0
	position = (origin + offset * (1.0 - enter) + Vector2.UP * 6.0 * leave).round()
	modulate.a = enter * (1.0 - leave) * (0.81 if older else 1.0)
	var shown := timing.size() if older or immediate else timing.bsearch(elapsed, false)
	spoken.visible_characters = mini(shown, spoken_count)
	if thought:
		thought.visible_characters = maxi(0, shown - spoken_count)
		thought.modulate.a = 1.0 if older or immediate else smoothstep(timing[spoken_count]-0.05, timing[spoken_count]+0.12, elapsed)
	queue_redraw()

func _glint(at: Vector2, r: float, color: Color) -> void:
	var rays := PackedVector2Array()
	for i in 8:
		rays.append(at + Vector2.from_angle(i * PI / 4) * (r if i % 2 == 0 else r * 0.32))
	draw_colored_polygon(rays, color)

func _draw() -> void:
	var w := size.x
	var h := size.y
	var frame := PackedVector2Array([Vector2(0,7), Vector2(7,0), Vector2(w,0), Vector2(w,h-9), Vector2(w-9,h), Vector2(0,h), Vector2(0,7)])
	draw_colored_polygon(frame, Color("#161a30f5"))
	draw_polyline(frame, Color(accent,0.55), 1, true)
	draw_colored_polygon(PackedVector2Array([Vector2(1,8),Vector2(8,1),Vector2(margin+6,1),Vector2(margin-9,h-1),Vector2(1,h-1)]), Color(accent,0.13))
	var face_box := Rect2(6,roundf((h-face_size)*0.5),face_size,face_size)
	draw_rect(face_box, Color("#625878"))
	for texture in face:
		if texture == WhiteCloth.Fabric:
			var ratio := face_box.size / FaceRegion.size
			var placement := Transform2D(0, ratio, 0, face_box.position - FaceRegion.position * ratio)
			draw_mesh(WhiteCloth.band(WhiteCloth.FRONT), texture, placement)
		else:
			draw_texture_rect_region(texture, face_box, FaceRegion)
	draw_rect(face_box.grow(1),Color(accent,0.8),false,1)
	var jewel := face_box.end - Vector2(0,2)
	draw_circle(jewel, 7.0, Color("#171c31"),true,-1,true)
	_glint(jewel, 5.5 + 2.0 * sin(PI * minf(age / 0.35,1.0)), accent)
	if thought:
		var center := Vector2(margin + 7, thought.position.y + thought.get_line_height() * 0.5)
		var lilac := Color("#cfb5ef",thought.modulate.a)
		draw_circle(center, 2.5, lilac, true,-1,true)
		draw_circle(center+Vector2(-4,4), 1.25, lilac, true,-1,true)
	var end := w - 10
	var pulse := 1.0 - smoothstep(0.35, 1.1, age)
	var marker := Vector2(end-8, 8)
	if spoken.get_line_count() > 1:
		marker.x = w - 7
		_glint(marker, 3.0, accent)
	elif magic:
		_glint(marker, 4.5 + pulse * 2, accent)
		_glint(marker + Vector2(7,4), 2, accent)
	else:
		for i in 5:
			var amplitude := (1.0 + sin(age * 21.0 + i * 1.8)) * pulse
			var bar := roundf(1.0 + (3 - absi(i-2)) * (0.55 + amplitude * 0.48))
			draw_rect(Rect2(marker.x-6+i*3,marker.y-bar,1.5,bar*2),Color(accent,0.9))
	var length := end - margin
	var remaining := clampf(1.0 - age / lifetime,0.0,1.0)
	draw_rect(Rect2(margin,h-3,length,1),Color(accent,0.15))
	draw_rect(Rect2(margin,h-3,length*remaining,1),Color(accent,0.85))
