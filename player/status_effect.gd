extends RefCounted

enum Id { GAG, INTERFERENCE, LEG_LOW, LEG_HIGH, ANKLE, SOLE, TOES, LEGS_BOUND, ARM_LOW, ARM_HIGH, WRIST, PALM, FINGERS, ARMS_BOUND, BLINDFOLD, EXHAUSTED, AROUSAL, CLIMAX, AFTERGLOW, CORNER, OIL, BRACED, SCREW, THIN_HOOK, MARK, TINGLE, OVERDRIVE, BREATHLESS, NECK_PRESSURE, SAGE, ROUGH, FRICTION, LIP, WET, ENERGY, HYPNOSIS, SEAL, TOYS, ETIQUETTE, MANA, MANA_STRONG, GREET, BOW, TRAP_WALK, HESITATE }
# Names follow the status atlas order.
const Hypno := preload("res://mods/hypnosis/config.gd")
const FIRST_EFFECT := Id.HYPNOSIS + 1
static var effect_ids := Hypno.EFFECTS.keys()
static var NAMES := [
	"堵嘴", "施法干扰", "腿部束缚1级", "腿部束缚2级", "脚踝紧并", "脚掌紧并", "脚趾紧并",
	"双腿完全拘束", "手臂束缚1级", "手臂束缚2级", "手腕紧并", "手掌受限", "手指受限",
	"双臂完全拘束", "眼罩遮光", "力竭", "快感干扰", "高潮中", "高潮余韵", "尖锐角落", "润滑", "靠墙", "凸出螺丝", "细挂钩", "淫纹", "麻痒难耐", "无限火力", "呼吸不畅", "颈部压迫", "大贤者",
	"粗面借力", "防滑借力", "挡边借力", "湿紧", "能量饮料",
	"催眠"
] + effect_ids.map(func(id): return Hypno.EFFECTS[id].name)

static func detail(index: int) -> String:
	if index >= FIRST_EFFECT and index < NAMES.size():
		return Hypno.description(effect_ids[index - FIRST_EFFECT])
	return IMPACT.get(index, "")

# Shared by the status strip and the field guide.
const NEXT_RECOVERY := [
	"体力达 10 点可坐起、挪动和借力",
	"体力达 20% 可挣扎、滑脱、用工具和开箱",
	"体力达 35% 可起身慢走、跳跃、攻击和施法",
	"体力过半可正常行走和加速"
]
const IMPACT := {
	Id.HYPNOSIS: "每点法力抵抗 8%。清醒水晶或净心咒可降低催眠值。",
	Id.ENERGY: "每秒恢复 3 点体力",
	Id.ROUGH: "挣扎力量 +3",
	Id.FRICTION: "滑脱灵巧 +2",
	Id.LIP: "滑脱灵巧 +3",
	Id.WET: "滑脱门槛 −8 个百分点，解开耗时 +25%",
	Id.SAGE: "下次施法不限部位且必定成功，冷却翻倍",
	Id.BREATHLESS: "体力恢复速度 −40%，高潮声降为中声",
	Id.NECK_PRESSURE: "行动体力消耗　紧勒 +25% · 贴身 +10% · 松脱正常",
	Id.GAG:"口部道具栏停用",
	Id.LEG_LOW:"大腿受限，移速降低，更容易摔倒",
	Id.LEG_HIGH:"小腿或脚踝受限，移速大幅降低",
	Id.ANKLE:"双脚并拢，行走变慢",
	Id.SOLE:"移动时更容易摔倒",
	Id.TOES:"摔倒积蓄加快",
	Id.LEGS_BOUND:"移动、起身速度降低",
	Id.ARM_LOW:"手臂能触及的范围缩小",
	Id.ARM_HIGH:"手臂活动范围缩小，无法徒手解开拘束具",
	Id.WRIST:"手部触及范围缩小",
	Id.PALM:"手掌无法辅助挣扎或施法",
	Id.FINGERS:"手指无法辅助施法",
	Id.ARMS_BOUND:"双臂只能在身边小范围活动",
	Id.BLINDFOLD:"视野缩小，魔力控物停用",
	Id.EXHAUSTED:"力竭时仍可转向。体力达 10 点可坐起、挪动和借力，达 20%（至少 10 点）可挣扎、滑脱、用工具和开箱，达 35% 可站起、蹲下、慢走、跳跃、攻击和施法。",
	Id.BRACED:"靠墙时不会摔倒，还能借力起身"
}
