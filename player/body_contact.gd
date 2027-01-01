extends RefCounted

const Height := preload("res://items/item.gd").Height
const Footprint := preload("res://player/footprint.gd")
const Upper := preload("res://player/upper_rope_set.gd")
enum Area { ALL = 1, FRONT, REAR, FRONT_90, REAR_90, REAR_120, ARROW, REAR_270 }
const GROUND := 16
const LOW := Height.LOW
const MID := Height.MEDIUM
const HIGH := Height.HIGH

# Crouching uses standing directions and lowers the final standing height mask one step.
const CROUCHING := 3
const JACKET := -2
# Columns are standing, sitting, supine. Each cell pairs heights with its directional and ground areas.
const PROFILES := {
	&"neck_front": [[HIGH, Area.FRONT_90], [LOW, Area.FRONT_90], [0, Area.FRONT_90]],
	&"neck_back": [[HIGH, Area.REAR_90], [LOW, Area.REAR_90], [0, Area.REAR_90]],
	&"sleeve_zip": [[HIGH, Area.REAR_90], [LOW, Area.REAR_90], [0, Area.REAR_90]],
	&"head": [[MID | HIGH, Area.ALL], [MID, Area.ALL], [LOW, Area.ARROW | GROUND]],
	&"shoulder_left": [[MID | HIGH, Area.ALL], [MID, Area.REAR_270], [LOW, Area.REAR_270 | GROUND]],
	&"shoulder_right": [[MID | HIGH, Area.ALL], [MID, Area.REAR_270], [LOW, Area.REAR_270 | GROUND]],
	&"upper_arm": [[MID | HIGH, Area.REAR], [MID, Area.REAR], [LOW, Area.FRONT | GROUND]],
	&"forearm": [[MID, Area.REAR_120], [MID | LOW, Area.REAR_120], [LOW, Area.FRONT | GROUND]],
	&"hand": [[MID | HIGH, Area.ALL], [MID | LOW, Area.ALL | GROUND], [LOW, GROUND]],
	&"nipples": [[MID, Area.FRONT_90], [MID, Area.FRONT_90], [LOW, GROUND]],
	&"vagina": [[MID, Area.FRONT_90], [LOW, Area.FRONT_90], [LOW, GROUND]],
	&"anus": [[MID, Area.REAR_90], [LOW, Area.REAR_90 | GROUND], [LOW, GROUND]],
	&"thigh": [[MID, Area.ALL], [LOW, Area.ALL | GROUND], [LOW, Area.REAR | GROUND]],
	&"calf": [[LOW, Area.ALL], [MID | LOW, Area.ALL | GROUND], [MID | LOW, Area.REAR | GROUND]],
	&"foot": [[LOW, GROUND], [LOW, Area.FRONT | GROUND], [MID | LOW, Area.REAR | GROUND]],
	# Voluntary mouth actions retain their own aim even when the head can contact a fixture all around.
	&"mouth": [[MID | HIGH, Area.FRONT], [MID, Area.FRONT], [LOW, GROUND]],
}

const NO_SOURCES := []
const ARMS := [&"upper_arm", &"forearm"]
const SHOULDERS := [&"shoulder_left", &"shoulder_right"]

static func hand_sources(pose: int, rear: int) -> Array:
	if pose != CROUCHING:
		if rear in [Upper.Back.JAPANESE, JACKET]: return ARMS
		if rear == Upper.Back.PRAYER: return SHOULDERS
	return NO_SOURCES

static func heights(profile: StringName, pose: int, arm_bound: int, rear := -1) -> int:
	if profile == &"hand":
		var sources := hand_sources(pose, rear)
		if not sources.is_empty():
			return heights(sources[0], pose, arm_bound, rear) | heights(sources[1], pose, arm_bound, rear)
	if rear in [Upper.Back.JAPANESE, JACKET] and profile in [&"forearm", &"hand"]:
		return MID if pose in [0, CROUCHING] else LOW
	if pose == CROUCHING:
		var standing := heights(profile, 0, arm_bound, rear)
		return (standing >> 1) | (standing & LOW)
	if rear == Upper.Back.PRAYER and profile in [&"forearm", &"hand"]:
		# Above the elbow and the upper arm share a height profile.
		return PROFILES[&"upper_arm"][pose][0]
	if profile == &"hand":
		if pose == 0 and arm_bound > 0:
			return MID
		if pose == 1 and arm_bound >= 2:
			return LOW
	return PROFILES[profile][pose][0]

static func blocks_ground(profile: StringName, pose: int, rear: int) -> bool:
	# A low fixture is still reachable, even though the support surface isn't.
	return rear in [Upper.Back.JAPANESE, JACKET] and pose == 1 and profile in [&"forearm", &"hand"]

static func in_area(profile: StringName, pose: int, offset: Vector2, on_ground: bool, rear := -1) -> bool:
	if on_ground and blocks_ground(profile, pose, rear):
		return false
	var area: int = PROFILES[profile][0 if pose == CROUCHING else pose][1]
	if rear == JACKET and (profile in ARMS or profile == &"hand" or profile in SHOULDERS):
		if offset.y > 0.00001: return false
		area = Area.FRONT | (area & GROUND)
	if pose != 2 and ((profile == &"shoulder_left" and offset.x > 0.00001) or (profile == &"shoulder_right" and offset.x < -0.00001)):
		return false
	if on_ground and area & GROUND:
		var radii: Vector2 = Footprint.PROPORTIONS[pose] * Footprint.RADIUS
		if (offset / radii).length_squared() <= 1.00001:
			return true
	match area & ~GROUND:
		Area.ALL: return true
		Area.ARROW: return Footprint.near_arrow(offset, pose)
	if offset.is_zero_approx():
		return false
	match area & ~GROUND:
		Area.FRONT: return offset.y <= 0.00001
		Area.REAR: return offset.y >= -0.00001
		Area.FRONT_90: return absf(Vector2.UP.angle_to(offset)) <= PI / 4.0 + 0.00001
		Area.REAR_90: return absf(Vector2.DOWN.angle_to(offset)) <= PI / 4.0 + 0.00001
		Area.REAR_270: return absf(Vector2.DOWN.angle_to(offset)) <= 3.0 * PI / 4.0 + 0.00001
		Area.REAR_120: return absf(Vector2.DOWN.angle_to(offset)) <= PI / 3.0 + 0.00001
	return false
