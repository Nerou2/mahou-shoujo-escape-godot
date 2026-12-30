extends RefCounted

const A = preload("res://mods/k9/actions.gd")
const B = A.B
const Root = "res://mods/k9/art/"
const Poses = {"kneel":"跪姿", "crawl":"爬行", "prone":"趴下", "stand":"站立"}
const Specs = {"light":"轻型", "standard":"强化", "plus":"Plus"}

static func paw(item) -> String:
	if not item: return "—"
	return Specs.get(item.k9_spec, "—") + (" · 锁" if item.has_lock else "")

static func resolve(actor, rear: bool, ending: bool) -> Dictionary:
	var b = actor.body
	if not A.active(b): return {}
	var f = b.binding_at(&"armbinder") if A.front(b) else null
	var h = b.binding_at(&"thigh_root") if A.hind(b) else null
	var tail := false
	for slot in b.egg_slots():
		if b.binding_at(slot).kind == B.Kind.K9_TAIL: tail = true
	var gear := "both" if f and h else ("fore" if f else ("hind" if h else "tail"))
	if tail and (f or h): gear += "_tail"
	var pose := "kneel"
	if actor.k9_prone: pose = "prone"
	elif actor.posture == actor.Posture.SUPINE: pose = "crawl"
	elif actor.posture == actor.Posture.STANDING: pose = "stand"
	var side := "back" if rear else "front"
	var base := pose + "_" + side + "_" + gear
	var mouth = b.binding_at(&"mouth")
	var eyes = b.binding_at(&"eyes")
	var special: bool = mouth != null and mouth.dildo_gag and mouth.trait_of("ball") > 0
	var gagged: bool = mouth != null and mouth.trait_of("ball") > 0
	var blind: bool = eyes != null and eyes.kind == B.Kind.BLINDFOLD
	# Optional gag and blindfold files stay out of paths, so the 148-name list is unchanged.
	var head := ""
	if gagged and blind: head = base + "_gag_blind.png"
	elif gagged: head = base + "_gag.png"
	elif blind: head = base + "_blind.png"
	var paths: Array[String] = []
	if ending: paths.append(base + "_locked.png")
	if (f or h) and (not f or f.k9_spec == "plus") and (not h or h.k9_spec == "plus"):
		paths.append(base + "_plus.png")
	if special: paths.append(base + "_special.png")
	paths.append(base + ".png")
	return {"pose":pose, "rear":rear, "paths":paths, "head":head, "fore":paw(f), "hind":paw(h),
		"tail":"已装备" if tail else "—", "mouth":("特殊" if special else ("普通" if mouth else "—")) + (" · 锁" if mouth and mouth.has_lock else "")}

# Exports contain imported textures. External fixtures use the raw PNG reader.
static func read_png(path: String, wide: bool) -> Texture2D:
	if path.begins_with(Root) and ResourceLoader.exists(path):
		return load(path) as Texture2D
	if not FileAccess.file_exists(path): return null
	var file := FileAccess.open(path, FileAccess.READ)
	if not file or file.get_length() < 33 or file.get_length() > 16777216: return null
	file.big_endian = true
	if file.get_32() != 0x89504e47 or file.get_32() != 0x0d0a1a0a: return null
	if file.get_32() != 13 or file.get_32() != 0x49484452: return null
	var size := Vector2i(file.get_32(), file.get_32())
	var target := Vector2i(866,488) if wide else Vector2i(560,792)
	if size != target and size != target * 2: return null
	file.seek(0)
	var bitmap := Image.new()
	if bitmap.load_png_from_buffer(file.get_buffer(file.get_length())) != OK: return null
	return ImageTexture.create_from_image(bitmap)
