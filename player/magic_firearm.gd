extends RefCounted

const RESERVED_SLOTS := 4
const PISTOL := 1
const RIFLE := 2
const SNIPER := 3
const NAMES := ["","魔法手枪","魔法突击步枪","魔法狙击枪"]
const MANA := [0,8,4,16]
const DAMAGE := [0,12,6,45]
const INTERVAL := [0.0,0.42,0.14,1.45]
const RELOAD := [0.0,0.8,1.15,1.6]
const RANGE := [0.0,160.0,240.0,400.0]
const RECOIL := [0.0,1.45,0.85,6.2]
# Angular limits in degrees. RECOIL above is the visual kick in pixels.
const SPREAD := [0.0,1.6,1.1,0.3]
const KICK := [0.0,3.6,0.0,6.0]
const SETTLE := [0.0,0.56,0.32,0.75]
const FULL_BURST := 6
const SPRAY := [0.0,0.4,-0.7,-1.4,1.9,2.35,1.4,-2.0,-2.8,-1.35,1.0,2.4,3.1,1.6,-2.5,-3.3,-1.9,2.65,3.4,0.9]
const SPEED := [0.0,520.0,610.0,940.0]
const TINT := [Color.WHITE,Color("#ffce7b"),Color("#66e6ff"),Color("#d6aeff")]

static func deviation(rank: int, burst: int, recovery: float, roll: float, pleasure: float) -> float:
	var spread: float = SPREAD[rank]
	var kick: float = KICK[rank] * recovery / SETTLE[rank]
	if rank == RIFLE:
		# At full cadence follow the spray pattern. A short pause recentres it.
		var pressure := minf(1.0, recovery / (SETTLE[RIFLE]-INTERVAL[RIFLE]))
		kick = SPRAY[burst] * pressure
		spread *= 1.0 + pressure * minf(float(burst) / FULL_BURST, 1.0)
	var multiplier := 1.0 + maxf(0.0,pleasure-50.0) * 0.05
	return deg_to_rad((kick + roll * spread) * multiplier)

static func spell_limit(total: int) -> int:
	return total - RESERVED_SLOTS if total >= RESERVED_SLOTS else total

static func capacity(rank: int, spare: int) -> int:
	if not rank or spare < RESERVED_SLOTS: return 0
	if rank == RIFLE: spare *= 2
	if rank == SNIPER: spare = floori(spare * 0.5)
	return spare

static func effect(rank: int) -> String:
	var size: String = ["","×1","×2","÷2，向下取整"][rank]
	return String(TranslationServer.translate("%s　装弹量 %s\n装填每发 %d 魔力")) % [TranslationServer.translate(NAMES[rank]),TranslationServer.translate(size),MANA[rank]]
