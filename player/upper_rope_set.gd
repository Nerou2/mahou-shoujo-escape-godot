extends RefCounted

# All surviving pieces share the same choice of methods. Each piece keeps
# its own durability in the normal binding slot, including each shoulder.
enum Front { BOX, JAPANESE }
enum Back { JAPANESE, STRAIGHT, PRAYER }
const PRAYER_FALL_FACTOR := 1.25
const PRAYER_POSTURE_FACTOR := 1.25
const FRONT_NAMES := ["箱式紧缚", "日式紧缚·前"]
const BACK_NAMES := ["日式紧缚·后", "直臂缚", "后手观音缚"]
const FRONT_LABELS := ["箱式", "日式前缚"]
const BACK_LABELS := ["日式后缚", "直臂缚", "后手观音缚"]
const SHOULDERS := [&"shoulder_left", &"shoulder_right"]
const INNER_SHOULDERS := {&"shoulder_left": &"rope_shoulder_left", &"shoulder_right": &"rope_shoulder_right"}
const CHEST_ANCHORS := [&"mid_upper_arm", &"above_elbow"]
const FRONT_SLOTS := SHOULDERS + CHEST_ANCHORS
# Keep the cuff target stable even when either layer is removed mid-action.
const WRIST_SLOT := &"wrist_rope"
const JAPANESE_BACK := [&"mid_forearm", WRIST_SLOT]
const BACK_SLOTS := [&"below_elbow"] + JAPANESE_BACK
const ALL_SLOTS := FRONT_SLOTS + BACK_SLOTS

var front: Front
var back: Back
var grade: int

func _init(face: Front, rear: Back, level: int) -> void:
	front = face
	back = rear
	grade = level

static func slots_for(rear: int, sleeved := false) -> Array:
	if sleeved: return INNER_SHOULDERS.values() + CHEST_ANCHORS + BACK_SLOTS
	return FRONT_SLOTS + JAPANESE_BACK if rear == Back.JAPANESE else ALL_SLOTS

static func prayer_effect_text() -> String:
	return String(TranslationServer.translate("摔倒值获得量 +%d%%，换姿耗时 +%d%%。")) % [
		roundi((PRAYER_FALL_FACTOR - 1.0) * 100), roundi((PRAYER_POSTURE_FACTOR - 1.0) * 100)]
