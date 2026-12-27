extends RefCounted

const Mode := preload("res://modpanel/availability.gd")
const NAMES := {
	"pace":"移速不受拘束和装备减速",
	"gait":"站立和蹲姿不强制跳跃或挪动",
	"direct":"站、蹲、坐、躺可直接互换",
	"posture_speed":"换姿速度不受拘束和装备减速",
}

static var pace := false
static var gait := false
static var direct := false
static var posture_speed := false

static func configure(values: Dictionary) -> void:
	if not Mode.allows_panel(): values = {}
	pace = values.get("pace", false)
	gait = values.get("gait", false)
	direct = values.get("direct", false)
	posture_speed = values.get("posture_speed", false)
