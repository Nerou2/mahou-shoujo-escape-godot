extends RefCounted

const K9 = preload("res://mods/k9/distribution.gd")
const K9Terms = preload("res://mods/k9/k9_terms.gd")

const Body := preload("res://player/body_parts.gd")
const Binding := Body.Binding
const Upper := Body.Upper
const Options := preload("res://factory/display_options.gd")
const NAMES := ["无警戒", "低警戒", "中警戒", "高警戒"]
const INSPECTION_SECONDS := [240.0, 240.0, 180.0, 120.0]
const BASE := [&"mouth", &"wrist", &"ankle", &"vagina_outer"]
const LOW_START_EXTRA := [&"above_elbow", &"below_elbow", &"above_knee", &"below_knee", &"thigh_root"]
const MEDIUM := [&"above_knee", &"below_knee", &"thigh_root", &"above_elbow", &"below_elbow"]
const CALF_SITES := [&"below_knee", &"mid_calf"]
const BASE_FIT := [0.60, 0.75, 1.00, 1.20]
# One category roll per action. The last two rows refine high alert at 90 and 100.
const LOADOUT := [
	{"cuff":10, "accessory":0,  "eggs":0, "limit":0, "notice":""},
	{"cuff":20, "accessory":15, "eggs":0, "limit":0, "notice":"乳环"},
	{"cuff":30, "accessory":20, "eggs":1, "limit":2, "notice":"三级拘束具、铃铛项圈、震动乳环、跳蛋和震动棒"},
	{"cuff":40, "accessory":25, "eggs":2, "limit":3, "notice":"四级拘束具和单手套"},
	{"cuff":50, "accessory":30, "eggs":2, "limit":3, "notice":"加固单手套"},
	{"cuff":50, "accessory":35, "eggs":3, "limit":3, "notice":"乳胶全身拘束衣Ⅰ型"},
]
# Read the current tier at contact, including for plates placed before a tier change.
const TRAPS := [
	{"bindings":2, "devices":2, "mark":600.0, "overdrive":60.0, "alarm":6},
	{"bindings":2, "devices":2, "mark":600.0, "overdrive":60.0, "alarm":6},
	{"bindings":3, "devices":2, "mark":720.0, "overdrive":75.0, "alarm":10},
	{"bindings":4, "devices":3, "mark":900.0, "overdrive":90.0, "alarm":14},
]
# Cumulative Lv2 and Lv3 thresholds, indexed by security_stage. The rest is Lv4.
const TURRET_THRESHOLDS := [Vector2i(95,100), Vector2i(80,100), Vector2i(35,90),
	Vector2i(10,55), Vector2i(0,25), Vector2i(0,10)]

func turret_grade(roll: int) -> int:
	var limits: Vector2i = TURRET_THRESHOLDS[security_stage]
	return 2 if roll < limits.x else (3 if roll < limits.y else 4)

const TRAP_CUFF_ALTERNATIVE_FIT := 1.5
static var initial := 0
static var hardcore_requested := false
# A protected run tracks subsequent changes relative to its opening. Direct
# writes to the menu or the ordinary live value do not replace that baseline.
var _from_max := -1
var value := 0:
	get: return 100 - _from_max if _from_max >= 0 else value
var order := {}
var uniform_grade: int:
	get: return mini(4,maxi(2,tier+1)+int(order.get("grade",0)))
var straight_arms: bool:
	get: return tier==3 or order.has("sleeve") or order.has("suit")

# Build these limits from the same seeded opening as the equipment preview.
# Only fitting choices change this cache. A menu owns it for one draft seed.
const FIT_KEYS := [K9Terms.KEY,"mask","harness","sleeve","heels","finger","suit","snug","grade","extra"]
var _draft_seed := -1
var _draft_stats := Vector2i.ZERO
var _has_decoy := false
var _has_stock := false
var _fits := {}
var _issued_extra := 0

func configure_departure(build, run_seed: int) -> void:
	_draft_seed = run_seed
	_fits.clear()
	_draft_stats = Vector2i(build.points.x + build.skill(&"power"),build.points.y)
	_has_decoy = build.skill(&"projection") >= 3 and build.DECOY in build.loadout
	_has_stock = build.progress.archive.stock.keys().any(build.progress.is_known_stock_key)

func _fitting(selection: Dictionary, adjust := "", level := 0) -> Dictionary:
	var choices := {}
	for field in FIT_KEYS:
		var rank: int = level if field==adjust else selection.get(field,0)
		if rank: choices[field] = rank
	var cache_key := [value,choices]
	if _fits.has(cache_key): return _fits[cache_key]
	var body := Body.new()
	body.primary_family = Binding.Family.ROPE if _draft_seed & 1 else Binding.Family.LEATHER
	opening(body,choices,_draft_seed)
	var grades := {}
	var tension := {}
	for slot in body._worn:
		var item := body.binding_at(slot)
		grades[slot] = item.level
		tension[slot] = Vector2(item.durability,item.slip_durability)
	var collar := body.binding_at(&"neck")
	var facts := {"locks":_lock_candidates(body,choices.get(K9Terms.KEY,0)>=2).size(),
		"shock":collar!=null and collar.kind==Binding.Kind.SHOCK_COLLAR,
		"tags":body.tamper_candidates().size(),"extra":_issued_extra,
		"grade":grades,"snug":tension,"heels":body.is_worn(&"footwear")}
	body.free()
	if _fits.size()>=48: _fits.clear()
	_fits[cache_key] = facts
	return facts

func lock_count(selection: Dictionary, level: int) -> int:
	return mini(_fitting(selection).locks,[0,2,4,999][level])

func _draft_block(key: String, level: int, selection: Dictionary) -> String:
	match key:
		"weak","clumsy":
			if level > (_draft_stats.x if key=="weak" else _draft_stats.y):
				return "基础力量不足" if key=="weak" else "基础灵巧不足"
		"no_cargo":
			if not _has_stock: return "仓库没有可带入的物品"
		"tamper":
			if not _has_decoy: return "需携带替身术和三级替身术增强"
		"weak_start":
			if not selection.has("early"): return "需先选突击检查"
		"early_iron":
			if value==100: return "满警戒时铁男已苏醒"
		"line_shift":
			if not Options.foundry: return "当前地图没有红外线"
		"shock_detection":
			if not Options.shock_collar_enabled or not _fitting(selection).shock: return "开局未佩戴电击项圈"
		"tag":
			if _fitting(selection).tags < (1 if level==1 else 3): return "可标记的拘束具不足"
		"padlocks":
			if _fitting(selection).locks <= [0,0,2,4][level]: return "没有更多可上锁的装备"
		"extra":
			if _fitting(selection,key,level).extra < level: return "可配发的部位不足"
		"heels":
			if not _fitting(selection,key,level).heels: return "足部无法穿戴"
		"grade","snug":
			if _fitting(selection,key,level)[key]==_fitting(selection,key,level-1)[key]:
				return "没有可升级的拘束具" if key=="grade" else "没有可收紧的拘束具"
	return ""

# Check the whole initial pool, not just the outcome for this seed.
func unavailable(key: String, level: int, selection: Dictionary) -> String:
	var conflict := K9Terms.reason(key, selection)
	if not conflict.is_empty(): return conflict
	var k9_start: bool = selection.get(K9Terms.KEY,0)>=2
	if _draft_seed>=0 and k9_start:
		if key in ["mask","harness","finger"]: return "K9 已覆盖该部位"
	var supplied := false
	match key:
		"mark":
			if selection.has("permanent_mark"): return "已选永久淫纹"
		"elite":
			if value<40: return "初始警戒需达到 40"
		"mask","finger": supplied=tier==3
		"harness": supplied=tier>=2
		"sleeve": supplied=sleeve_kind!=-1 and (level==1 or sleeve_kind==Binding.Kind.REINFORCED_ARMBINDER)
		"suit": supplied=value==100 and level==1
		"shackles": supplied=loadout.cuff>0
		"grade":
			if maxi(2,tier+1)+level>4: return "已达等级上限"
		"padlocks":
			if tier==3 and not k9_start: return "初始装备已上锁"
		"extra":
			if tier==3 and not k9_start: return "四肢已配满"
		"repeat":
			for k in ["mask","harness","sleeve","heels","finger","suit","snug","padlocks","grade","extra"]:
				if selection.has(k): return ""
			return "先选择初始装备或规格"
	if supplied: return "当前警戒可能配发"
	return _draft_block(key,level,selection) if _draft_seed>=0 else ""

func prune(selection: Dictionary) -> void:
	# Fit the requested pieces before evaluating dependent restrictions.
	var keys := FIT_KEYS + selection.keys().filter(func(k): return not k in FIT_KEYS and k!="repeat") + ["repeat"]
	for key in keys:
		if not selection.has(key): continue
		var level: int = selection[key]
		while level>0 and unavailable(key,level,selection):
			if key not in ["extra","weak","clumsy","padlocks","tag","snug","grade"]: level=0
			else: level-=1
		if level: selection[key]=level
		else: selection.erase(key)

func opening(body: Body, selection: Dictionary, run_seed: int) -> void:
	var roll := RandomNumberGenerator.new()
	roll.seed=run_seed ^ 0x53544152
	_issued_extra = 0
	order=selection
	if selection.get(K9Terms.KEY, 0) in [2,3]:
		K9.opening(self,body,roll)
	else:
		apply_uniform(body, roll)
		finish_order(body, roll)
	order={}

func finish_order(body: Body, roll: RandomNumberGenerator, shoes_pending:= false, k9_start := false, retained := []) -> void:
	if order.is_empty(): return
	var original_suit:=body.binding_at(Binding.SUIT_FRONT)
	var shoes_issued := tier == 3 and not body.sealed_suit and not shoes_pending
	if original_suit and order.has("repeat"):
		body.remove_binding(Binding.SUIT_FRONT,&"")
	var kinds := {
		&"eyes":Binding.Kind.BLINDFOLD, &"mouth":Binding.Kind.HARNESS_GAG,
		&"fingers":Binding.Kind.FINGER_CUFFS, &"footwear":Binding.Kind.HIGH_HEELS,
		&"armbinder":Binding.Kind.REINFORCED_ARMBINDER if order.get("sleeve")==2 or value>=90 else Binding.Kind.ARMBINDER
	}
	for pair in [["mask",&"eyes"],["harness",&"mouth"],["finger",&"fingers"],["heels",&"footwear"],["sleeve",&"armbinder"]]:
		if not order.has(pair[0]) or (k9_start and pair[0] == "harness"): continue
		var slot: StringName=pair[1]
		var current:=body.binding_at(slot)
		if slot == &"eyes": kinds[slot] = current.kind if current else _roll_mask(roll)
		if current and slot==&"armbinder" and current.trait_of("sleeve") >= 2:
			kinds[slot]=current.kind
		elif slot == &"armbinder" and body.primary_family == Binding.Family.ROPE:
			kinds[slot] = choose_sleeve(body,kinds[slot],roll,uniform_grade)
		if current and slot==&"mouth" and (current.kind==Binding.Kind.HARNESS_GAG or _keep_mouthpiece(current)): continue
		# High alert already issued the shoes before the outer sole layer.
		if current and slot==&"footwear" and shoes_issued:
			body.add_lock(slot)
			continue
		var locked:=slot==&"footwear" or tier==3 or (current!=null and current.has_lock)
		var variant := slot==&"mouth" and current!=null and current.dildo_gag
		var locked_parts: Array[StringName] = []
		if slot == &"armbinder" and current and current.trait_of("sleeve") and not locked:
			for part in Body.SHOULDERS + Body.BAND_SITES.keys():
				var strap := body.binding_at(part)
				if strap and strap.has_lock: locked_parts.append(part)
		body.equip_binding(slot,kinds[slot],variant,locked,uniform_grade==3,uniform_grade==4,fit,tier,false,true,roll)
		for part in locked_parts: body.add_lock(part)
	var pool := Body.LIMBS[1].duplicate()
	pool.append(&"neck")
	if body.primary_family==Binding.Family.LEATHER and not body.is_worn(&"armbinder"): pool.append_array(Body.LIMBS[0])
	var remaining: int=order.get("extra",0)
	while remaining>0 and not pool.is_empty():
		var slot: StringName=pool.pop_at(roll.randi_range(0,pool.size()-1))
		if body.is_worn(slot) or body.fitting_blocked(slot) or (slot == &"sole" and body.wearing_heels): continue
		fit_uniform_piece(body,slot,roll)
		if body.is_worn(slot):
			remaining-=1
			_issued_extra+=1
	if original_suit and not body.is_worn(Binding.SUIT_FRONT):
		if tier==3: original_suit.has_lock=true
		body.commit_binding(Binding.SUIT_FRONT,original_suit)
	elif order.has("suit") and not body.is_worn(Binding.SUIT_FRONT):
		body.equip_binding(Binding.SUIT_FRONT,Binding.Kind.LATEX_SUIT_II if order.suit==2 else Binding.Kind.LATEX_SUIT,false,tier==3,false,false,fit,tier,false,true,roll)
	elif value == 100 and not k9_start and not body.is_worn(Binding.SUIT_FRONT):
		fit_uniform_piece(body,Binding.SUIT_FRONT,roll)
	if order.has("padlocks"):
		var candidates := _lock_candidates(body,k9_start)
		if retained: candidates = candidates.filter(func(item): return item not in retained)
		var count: int=[0,2,4,candidates.size()][order.padlocks]
		var locking: Array[Binding]=[]
		for i in mini(count,candidates.size()):
			locking.append(candidates.pop_at(roll.randi_range(0,candidates.size()-1)))
		body.padlock(locking)

func _lock_candidates(body: Body, k9_start: bool) -> Array[Binding]:
	var candidates: Array[Binding]=[]
	for item: Binding in body._worn.values():
		if k9_start and (not item.k9_spec.is_empty() or item == body.binding_at(&"mouth")): continue
		var complete:=item.suit_locks==3 if item.kind==Binding.Kind.LATEX_SUIT else item.has_lock
		if item.trait_of("lockable") and not complete and item not in candidates: candidates.append(item)
	return candidates

var tier: int:
	get: return tier_for(value)
var security_stage: int:
	get: return 5 if value >= 100 else (4 if value >= 90 else tier)
var loadout: Dictionary:
	get: return LOADOUT[security_stage]
var trap: Dictionary:
	get: return TRAPS[tier]
var sleeve_kind: int:
	get:
		if value >= 90: return Binding.Kind.REINFORCED_ARMBINDER
		return Binding.Kind.ARMBINDER if tier == 3 else -1
var fit: float:
	get: return (BASE_FIT[tier] + maxi(0,value - 70) * 0.01)*(1.0+0.1*int(order.get("snug",0)))

static func tier_for(points: int) -> int:
	if points >= 70: return 3
	if points >= 40: return 2
	return int(points >= 20)

func start_at_maximum() -> void:
	_from_max = 0

func change(delta: int, forged := false) -> void:
	var next := clampi(value + delta, 70 if value >= 70 and not forged else 0, 100)
	if _from_max >= 0: _from_max = 100 - next
	else: value = next

# One entry per set, independent of the number of occupied arm slots.
# Handcuffs can share the wrist with a rope set.
func _upper_site(body: Body, point: StringName) -> bool:
	return body.primary_family == Binding.Family.ROPE and (point in Upper.ALL_SLOTS or point == &"wrist")

func _can_add_upper(body: Body, wrist_will_be_cuffed := false, straight := false) -> bool:
	var rear := Upper.Back.PRAYER if body.wearing_prayer_bag() else Upper.Back.STRAIGHT
	if straight and (not body.upper_rope or body.upper_rope.back != rear):
		return body.can_equip_upper_rope(rear, false, wrist_will_be_cuffed)
	if body.upper_rope: return body.can_refit_upper_rope(wrist_will_be_cuffed)
	return Upper.Back.values().any(body.can_equip_upper_rope.bind(false,wrist_will_be_cuffed))

func _fit_upper(body: Body, rng: RandomNumberGenerator, straight := false, trap := false, grade := 0) -> bool:
	var tightness := _trap_fit(&"") if trap else fit
	var wrist_fit := TRAP_CUFF_ALTERNATIVE_FIT if trap else fit
	var rear := Upper.Back.PRAYER if body.wearing_prayer_bag() else Upper.Back.STRAIGHT
	if straight and (not body.upper_rope or body.upper_rope.back != rear):
		var face := body.upper_rope.front if body.upper_rope else rng.randi_range(0,Upper.Front.size()-1)
		return body.equip_upper_rope(face, rear, grade if grade else tier + 1, tightness, false, wrist_fit)
	if body.upper_rope: return body.refit_upper_rope(tightness, false, wrist_fit)
	var choices := Upper.Back.values().filter(body.can_equip_upper_rope)
	if choices.is_empty(): return false
	var front := rng.randi_range(0,Upper.Front.size()-1)
	var back: int = choices[rng.randi_range(0,choices.size()-1)]
	return body.equip_upper_rope(front,back,grade if grade else maxi(2,tier+1),tightness,false,wrist_fit)

# Older escort queues could place the chest wrap before the front tie.
func order_chest_rope(body: Body, points: Array) -> void:
	if body.primary_family != Binding.Family.ROPE or &"nipples_outer" not in points: return
	var tie := points.find_custom(func(point): return point in Upper.ALL_SLOTS)
	if tie < 0:
		if not body.can_equip_chest_rope(): points.erase(&"nipples_outer")
	elif points.find(&"nipples_outer") < tie:
		points.erase(&"nipples_outer")
		points.insert(tie, &"nipples_outer")

# Pick the hand configuration once, before adding sites to a queue or pool.
func _hand_points(body: Body, rng: RandomNumberGenerator, sets_only := false) -> Array:
	var rope := body.primary_family == Binding.Family.ROPE
	var options := []
	if (rope or tier >= 2) and body.can_equip_tape(Binding.Kind.TAPE_SEPARATE):
		options.append(Binding.TAPE_HANDS[0])
	if tier == 3 and body.can_equip_tape(Binding.Kind.TAPE_TOGETHER):
		options.append(Binding.TAPE_OUTER)
	if not options.is_empty():
		if sets_only or body.covered_by_tape(&"palm") or Binding.PALM_AND_FINGERS.all(body.is_worn) or rng.randi_range(0,99) < (75 if rope else 25):
			return [options.back() if rope else options[rng.randi_range(0,options.size()-1)]]
	return [] if sets_only else Binding.PALM_AND_FINGERS

func _roll_cuff(rng: RandomNumberGenerator) -> bool:
	return rng.randi_range(0,99) < loadout.cuff

func _ankle_shackle(rng: RandomNumberGenerator, fitting_suit := false) -> Binding.Kind:
	if not fitting_suit and rng.randi_range(0,1) == 1: return Binding.Kind.ANKLE_STOCKS
	return Binding.Kind.ANKLE_SHACKLES if tier == 3 else Binding.Kind.SHORT_ANKLE_SHACKLES

func _random_site(point: StringName) -> bool:
	return point in Binding.CUFFS_BY_SLOT or point == &"palm" or point in Binding.TAPE_SLOTS

# Floor traps keep their own preset tension.
func _trap_fit(point: StringName) -> float:
	if point == &"ankle" and tier < 3: return 1.0
	if _random_site(point): return TRAP_CUFF_ALTERNATIVE_FIT
	return maxf(0.75, fit)

# Roll after choosing a site so extra variants do not increase its draw weight.
func _fit_limb(body: Body, point: StringName, rng: RandomNumberGenerator, locked: bool, with_upper := false, trap := false, grade := 0, fitting_suit := false) -> void:
	var current := body.binding_at(point)
	if current and current.family == Binding.Family.CUFF: return
	var kind := body.default_kind(point)
	if point == &"eyes": kind = current.kind if current else _roll_mask(rng)
	if point == &"wrist" and (with_upper or body.is_worn(Upper.WRIST_SLOT)):
		# A standalone wrist binding must give way to the incoming set.
		if not current and not _roll_cuff(rng): return
		kind = Binding.Kind.HANDCUFFS
	elif point in Binding.CUFFS_BY_SLOT:
		if _roll_cuff(rng):
			if point == &"ankle":
				kind = _ankle_shackle(rng, fitting_suit)
			else:
				kind = Binding.CUFFS_BY_SLOT[point][0]
		elif point == &"ankle" and body.allows_kind(Binding.Kind.LEATHER_ANKLE_CUFFS) and rng.randi_range(0,1) == 1:
			kind = Binding.Kind.LEATHER_ANKLE_CUFFS
	var tightness := _trap_fit(point) if trap else fit
	var metal: bool = Binding.Traits.row(kind).family == Binding.Family.CUFF
	if not grade: grade = maxi(2,tier+1)
	body.equip_binding(point, kind, false, locked, grade == 3, grade == 4, 1.0 if metal else tightness)

# Equipment requests must not collide with egg placement sites in the queue.
const PULL_FITTING := &"pull_fitting"
const INSERT_FITTING := &"insert_wand"
const ROLL_SLEEVE := &"roll_sleeve"

func _uniform_points(body: Body, points: Array, rng: RandomNumberGenerator) -> Array:
	var result := []
	for point in points:
		if point in Binding.PALM_AND_FINGERS:
			if point == &"palm":
				result.append_array(Binding.PALM_AND_FINGERS if order.has("finger") else _hand_points(body,rng))
		elif point != &"wrist" and _upper_site(body,point):
			if Upper.WRIST_SLOT in result: continue
			if _can_add_upper(body, &"wrist" in result, straight_arms):
				result.append(Upper.WRIST_SLOT)
		elif point in [INSERT_FITTING,PULL_FITTING] or body.allows_kind(body.default_kind(point)):
			result.append(point)
	order_chest_rope(body,result)
	return result

# Refit existing restraints first so repeated captures do not fill every site.
func _custody_site(body: Body, sites: Array, rng: RandomNumberGenerator) -> StringName:
	var worn := sites.filter(func(site):
		var piece := body.binding_at(site)
		return piece != null and piece.kind != Binding.Kind.GARTER)
	var pool := sites if worn.is_empty() else worn
	return pool[rng.randi_range(0, pool.size() - 1)]

func _custody_limbs(body: Body, rng: RandomNumberGenerator) -> Array:
	if tier == 0: return [_custody_site(body, CALF_SITES, rng)]
	var legs := Body.THIGH_SITES + CALF_SITES
	if tier == 1: return [_custody_site(body, legs, rng)]
	# Reserve the wand anchor so fitting never creates a spare garter.
	var thigh := &"thigh_root"
	var calf := _custody_site(body, CALF_SITES, rng)
	legs.erase(thigh)
	legs.erase(calf)
	var sites := [thigh, calf, _custody_site(body, legs, rng)]
	if body.primary_family == Binding.Family.ROPE:
		sites.append(Upper.WRIST_SLOT)
	else:
		sites.append(_custody_site(body, [&"mid_upper_arm", &"above_elbow"], rng))
		sites.append(_custody_site(body, [&"below_elbow", &"mid_forearm"], rng))
	return sites

func uniform_slots(body: Body, rng := RandomNumberGenerator.new(), recapture := false) -> Array:
	var slots := BASE.duplicate()
	if tier < 2:
		slots.append_array(_custody_limbs(body,rng) if recapture else [&"below_knee"])
	if tier > 0: slots.append_array([&"nipples", &"nipples_outer"])
	if tier == 2:
		slots.append_array(_custody_limbs(body,rng) if recapture else MEDIUM)
	elif tier == 3:
		slots.append_array([&"eyes", &"neck"])
		for limb in Body.LIMBS:
			for point in limb:
				if point not in BASE: slots.append(point)
	if order.has("heels") and &"sole" in slots:
		slots.insert(slots.find(&"sole"), &"footwear")
	if body.fitting_blocked(&"toes") or order.has("heels"):
		slots.erase(&"toes")
	# Only fill vacancies on recapture. Keep each existing unit's clock and battery.
	if tier >= 2:
		var target: int = rng.randi_range(loadout.eggs,loadout.limit) if value >= 90 and value < 100 else loadout.eggs
		var missing := target - body.egg_slots().size()
		var sites := Binding.EGG_SITES.keys()
		for i in maxi(0,missing):
			slots.append(sites[rng.randi_range(0,sites.size()-1)])
		if recapture:
			if not body.is_worn(Binding.BEADS) and not body.covered_by_suit(Binding.BEADS):
				slots.append(PULL_FITTING)
			if not body.is_worn(Binding.INSERT) and not body.is_worn(Binding.WAND) and not body.covered_by_suit(Binding.INSERT):
				slots.append(INSERT_FITTING if rng.randi_range(0,1) else Binding.WAND)
		else:
			if not body.is_worn(Binding.WAND): slots.append(Binding.WAND)
			if tier == 3 and not body.is_worn(Binding.INSERT): slots.append(INSERT_FITTING)
	# The suit covers the other targets, so it must be fitted last.
	if sleeve_kind != -1 and not order.has("sleeve"): slots.append(&"armbinder")
	if value == 100 and not order.has("suit") and not order.has("heels") and not order.has("sleeve"): slots.append(Binding.SUIT_FRONT)
	var queue := _uniform_points(body,slots,rng)
	# Decide before fitting any new arm pieces. The escort saves this queue mid-transfer.
	if body.primary_family == Binding.Family.LEATHER and &"armbinder" in queue:
		var keep_inner := recapture and (Body.ARM_COVERAGE.any(body.is_worn) or body.is_worn(&"armbinder"))
		if not keep_inner and not order.has("finger"): queue[queue.find(&"armbinder")] = ROLL_SLEEVE
	return queue

func _roll_sleeve(body: Body, kind: int, rng: RandomNumberGenerator) -> int:
	if kind == Binding.Kind.REINFORCED_ARMBINDER:
		if body.primary_family == Binding.Family.ROPE:
			return Binding.Kind.PRAYER_BAG if rng.randi_range(0,1) else kind
		if not body.upper_rope and rng.randi_range(0,1) == 1:
			return Binding.Kind.PRAYER_ARMBINDER
	if kind == Binding.Kind.ARMBINDER and body.primary_family == Binding.Family.LEATHER and rng.randi_range(0,1) == 1:
		return Binding.Kind.JACKET
	return kind

func choose_sleeve(body: Body, kind: int, rng: RandomNumberGenerator, grade: int) -> int:
	var worn := body.binding_at(&"armbinder")
	if worn and worn.trait_of("sleeve") >= 2: return worn.kind
	var result := _roll_sleeve(body,kind,rng)
	if result != Binding.Kind.PRAYER_BAG: return result
	# A single combat fitting can arrive before the uniform's inner layers.
	if not body.upper_rope:
		var front := rng.randi_range(0,Upper.Front.size()-1)
		# The set's wrist rope replaces a standalone wrap. Metal cuffs stay in place.
		if not body.equip_upper_rope(front,Upper.Back.STRAIGHT,grade,fit,false,0.0,true): return kind
	elif not Upper.BACK_SLOTS.all(body.is_worn):
		body.refit_upper_rope(fit)
	if not body.covered_by_tape(&"palm") and not Binding.PALM_AND_FINGERS.all(body.is_worn):
		for hand in _hand_points(body,rng):
			if not body.is_worn(hand): _fit_limb(body,hand,rng,tier == 3,false,false,grade)
	return result

func _roll_mask(rng: RandomNumberGenerator) -> Binding.Kind:
	return Binding.Kind.HYPNO_VISOR if rng.randi_range(0, 3) == 0 else Binding.Kind.BLINDFOLD

func _roll_collar(rng: RandomNumberGenerator) -> Binding.Kind:
	if not Options.shock_collar_enabled:
		if tier >= 2 and rng.randi_range(0,1) == 1: return Binding.Kind.BELL_COLLAR
		return Binding.Kind.COLLAR
	if value < 40: return Binding.Kind.COLLAR
	if value >= 90: return Binding.Kind.SHOCK_COLLAR
	# Each of leather and bell gets 3/8 at medium alert, then 2/8 at high.
	var share := 3 if value < 70 else 2
	var roll := rng.randi_range(0,7)
	if roll < share: return Binding.Kind.COLLAR
	if roll < share * 2: return Binding.Kind.BELL_COLLAR
	return Binding.Kind.SHOCK_COLLAR

func _keep_collar(item: Binding) -> bool:
	if item.kind == Binding.Kind.SHOCK_COLLAR: return true
	return (not Options.shock_collar_enabled or value < 90) and (item.kind == Binding.Kind.BELL_COLLAR or item.charm != Binding.Charm.NONE)

func _keep_mouthpiece(item: Binding) -> bool:
	return item.trait_of("keeps_mouth") > 0

func _uniform_mouthpiece(current: Binding, rng: RandomNumberGenerator, recapture: bool) -> Binding.Kind:
	if tier == 3 and recapture and not current and not order.has("harness"):
		return _mouth_choice(4, rng)
	if tier == 3 or (current and current.kind == Binding.Kind.HARNESS_GAG) or (recapture and order.has("harness")):
		return Binding.Kind.HARNESS_GAG
	if not recapture or (current and current.dildo_gag):
		return Binding.Kind.HARNESS_GAG if tier >= 2 else Binding.Kind.BALL_GAG
	if tier == 2:
		return _mouth_choice(3, rng)
	# Only empty and light slots can draw a light replacement.
	if (not current or (current.trait_of("mouth_piece") and current.level == 1)) and rng.randi_range(0,3) < (3 if tier == 0 else 1):
		return _mouth_choice(1, rng)
	return _mouth_choice(2, rng)

func fit_uniform_piece(body: Body, point: StringName, rng := RandomNumberGenerator.new(), recapture := false) -> void:
	if point == PULL_FITTING:
		_equip_beads(body,rng,true)
		return
	if point == INSERT_FITTING:
		if tier >= 2: _roll_insert(body,rng,true)
		return
	if point == Binding.WAND:
		body.equip_wand(tier,0,true)
		return
	# Older saves can still have individual arm sites queued for recapture.
	if point != &"wrist" and _upper_site(body,point):
		_fit_upper(body,rng,straight_arms,false,uniform_grade)
		return
	if point in Binding.EGG_SITES:
		body.equip_egg(point, tier,true)
		return
	var roll_sleeve := point == ROLL_SLEEVE
	if roll_sleeve: point = &"armbinder"
	if Body.K9.blocks(body,point): return
	var current := body.binding_at(point)
	var locked := tier == 3 or (current != null and current.has_lock)
	if current and current.kind == Binding.Kind.LEATHER_ANKLE_CUFFS:
		body.add_lock(point)
		return
	if _random_site(point):
		var incoming := point == &"wrist" and tier >= 2 and body.primary_family == Binding.Family.ROPE and _can_add_upper(body,true,tier == 3)
		_fit_limb(body, point, rng, locked, incoming, false, uniform_grade, value == 100 or order.has("suit") or order.has("heels"))
		return
	# Refitting the base piece would detach the core or cover, or reroll an enchantment.
	var keep_collar := point == &"neck" and current != null and _keep_collar(current)
	var keep_gag := point == &"mouth" and current != null and (_keep_mouthpiece(current) or body.is_worn(Binding.MUZZLE))
	if keep_collar or keep_gag:
		if tier == 3: body.add_lock(point, keep_collar and value >= 90)
		return
	var kind := body.default_kind(point)
	if point == &"eyes": kind = current.kind if current else _roll_mask(rng)
	var variant := false
	match point:
		&"neck":
			if Options.shock_collar_enabled:
				if value < 90 and body.covered_by_suit(point): return
				kind = _roll_collar(rng)
		Binding.SUIT_FRONT:
			if body.is_worn(point): return
			kind = Binding.Kind.LATEX_SUIT
		&"armbinder":
			if sleeve_kind == -1: return
			if body.primary_family == Binding.Family.LEATHER:
				if body.wearing_jacket() and sleeve_kind == Binding.Kind.ARMBINDER:
					kind = Binding.Kind.JACKET
				elif current and current.trait_of("sleeve") >= 2:
					kind = current.kind
				else:
					# Older escort queues only have the slot name. Keep their existing inner pieces.
					kind = _roll_sleeve(body,sleeve_kind,rng) if roll_sleeve else sleeve_kind
			else:
				kind = choose_sleeve(body,sleeve_kind,rng,uniform_grade)
		&"nipples":
			if tier > 0:
				_equip_ring(body, rng if recapture and tier == 2 else null)
				return
		&"mouth":
			kind = _uniform_mouthpiece(current, rng, recapture)
			# Keep the existing lock without rerolling the rest of the uniform.
			if current and current.has_lock and not Binding.Traits.of(kind, "lockable"):
				kind = current.kind
			variant = Binding.Traits.of(kind, "ball") > 0 and (tier == 3 or (current != null and current.dildo_gag))
	body.equip_binding(point, kind, variant, locked, uniform_grade==3, uniform_grade==4, fit, tier,false,true,rng)

# Replace accessible lower grades before adding covers. A multi-site item is issued only once.
func _upgrade_rescue_wear(body: Body, rng: RandomNumberGenerator) -> void:
	var grade := uniform_grade
	if body.upper_rope and body.upper_rope.grade < grade and not body.fitting_blocked(Upper.WRIST_SLOT):
		body.refit_upper_rope(fit,false,fit,grade)
	for slot: StringName in body._worn.keys():
		var item := body.binding_at(slot)
		if not item or (item.gear and slot != item.gear.covered[0]): continue
		if body.fitting_blocked(slot) or body.blocked_by_chastity(slot): continue
		var kind := item.kind
		if item.trait_of("sleeve"):
			if sleeve_kind < 0 or item.trait_of("prayer_sleeve"): continue
			if item.trait_of("sleeve") < Binding.Traits.of(sleeve_kind,"sleeve"):
				kind = sleeve_kind
			elif item.level >= grade:
				continue
			if not body.can_wear_armbinder(kind): continue
		elif item.level >= grade or item.trait_of("key_only"):
			continue
		elif slot == &"mouth":
			if _keep_mouthpiece(item) or body.is_worn(Binding.MUZZLE): continue
			kind = _mouth_choice(grade,rng)
			if Binding.Traits.row(kind).grade <= item.level: continue
		elif not item.trait_of("upgradable") and slot != &"eyes":
			continue
		var variant := Binding.Traits.of(kind,"ball") > 0 and (tier == 3 or item.dildo_gag)
		body.equip_binding(slot,kind,variant,true,grade==3,grade==4,fit,tier,false,true,rng)

# Rescue fills gaps without running the escort's refit, recharge or replacement steps.
func _fit_rescue_piece(body: Body, point: StringName, rng: RandomNumberGenerator, keep_arms: bool) -> void:
	var slot := point
	match point:
		PULL_FITTING: slot = Binding.BEADS
		INSERT_FITTING: slot = Binding.INSERT
		ROLL_SLEEVE: slot = &"armbinder"
		&"nipples_outer": slot = body.chest_belt_slot()
	if body.blocked_by_chastity(slot) or body.fitting_blocked(slot,false): return
	if body.covered_by_armbinder(slot) or body.covered_by_tape(slot): return
	if point == &"nipples":
		if body.nipple_rings: return
	elif point == Upper.WRIST_SLOT and body.upper_rope:
		body.refit_upper_rope(fit,false,fit)
		return
	elif point not in Binding.EGG_SITES and body.is_worn(slot):
		return
	if slot == &"armbinder":
		if body.wearing_jacket(): return
		if keep_arms:
			# Random sleeve variants may replace the wrist tie or change the rope layout.
			if body.can_wear_armbinder(sleeve_kind):
				body.equip_binding(slot,sleeve_kind,false,true,uniform_grade==3,uniform_grade==4,fit,tier,false,true,rng)
			return
	fit_uniform_piece(body,point,rng,true)

static func rescue_uniform(body: Body, stage: int, rng := RandomNumberGenerator.new()) -> void:
	var rules := new()
	rules.value = [20,40,70,90,100,100][stage]
	rules.order = {"padlocks":3}
	if stage == 5: rules.order.suit = 2
	# Adding an outer layer can move an existing piece to another slot.
	var retained := body._worn.values()
	var keep_arms := body.upper_rope != null or Body.ARM_COVERAGE.any(body.is_worn)
	body.dress(func() -> void:
		rules._upgrade_rescue_wear(body,rng)
		for point in rules.uniform_slots(body,rng,true):
			rules._fit_rescue_piece(body,point,rng,keep_arms)
		rules.finish_order(body,rng,false,false,retained)
		# Leave temporary combat boosts in the factory.
		for item: Binding in body._worn.values():
			if item.motor:
				item.motor.set_overdrive(false)
				item.motor.end_combat()
	,1.5)

func apply_uniform(body: Body, rng := RandomNumberGenerator.new(), recapture := false) -> void:
	body.refill_beads()
	if tier == 1 and not recapture:
		var points := BASE + LOW_START_EXTRA + [&"nipples", &"nipples_outer"]
		for point in _uniform_points(body,points,rng):
			if point == &"wrist" and body.primary_family == Binding.Family.ROPE:
				_fit_limb(body,point,rng,false,true,false,uniform_grade)
			else:
				fit_uniform_piece(body,point,rng)
		return
	for point in uniform_slots(body,rng,recapture):
		fit_uniform_piece(body, point, rng, recapture)

func fit_trap_gear(body: Body, point: StringName, rng := RandomNumberGenerator.new()) -> void:
	if body.covered_by_suit(point): return
	if _upper_site(body,point) and (point != &"wrist" or _can_add_upper(body)):
		_fit_upper(body,rng,false,true)
		return
	if point in Binding.PALM_AND_FINGERS:
		var hands := _hand_points(body,rng)
		if hands.size() == 1: point = hands[0]
	_fit_limb(body,point,rng,true,false,true)

func head_trap(body: Body) -> void:
	var gag := body.binding_at(&"mouth")
	var harness := tier >= 2
	var upgrade := gag != null and gag.trait_of("mouth_piece") > 0 and (
		gag.level == 1 or (harness and (gag.level == 2 or gag.kind == Binding.Kind.OPENER)))
	# Even an equal-grade mouthpiece must be replaced if it cannot take the trap's lock.
	if not gag or not gag.trait_of("lockable") or upgrade:
		var kind := Binding.Kind.HARNESS_GAG if harness else Binding.Kind.BALL_GAG
		body.equip_binding(&"mouth", kind, gag != null and gag.dildo_gag, true, false, false, _trap_fit(&"mouth"))
	else:
		body.add_lock(&"mouth")
	# Lock existing gear in place so another plate cannot repair it or lower its grade.
	var mask := body.binding_at(&"eyes")
	if not mask or mask.level < maxi(2, tier + 1):
		fit_trap_gear(body, &"eyes")
	else:
		body.add_lock(&"eyes")

func _equip_beads(body: Body, rng: RandomNumberGenerator, controlled := false) -> bool:
	var hook := body.has_hook_anchor() and rng.randi_range(0,1) == 1
	return body.equip_beads(maxi(2,tier+1),controlled,Binding.Kind.ANAL_HOOK if hook else Binding.Kind.BEADS)

func _roll_insert(body: Body, rng: RandomNumberGenerator, controlled := false) -> bool:
	if body.is_worn(Binding.INSERT): return false
	var kind := Binding.Kind.INSERT_WAND if rng.randi_range(0,1) else Binding.Kind.CLASSIC_INSERT
	return body.equip_insert(tier, controlled, kind)

func stimulus_trap(body: Body, rng: RandomNumberGenerator) -> void:
	if body.covered_by_suit(&"nipples"): return
	var ring_added := false
	for i in trap.devices:
		# Roll again after each fitting. A ring and an outer wrap can share the chest.
		var choices: Array[Binding.Kind] = []
		if not ring_added:
			for ring in Binding.CHOICES_BY_SLOT[&"nipples"]:
				if ring == Binding.Kind.BELL_RING and tier < 2: continue
				if body.can_fit_ring(ring): choices.append(ring)
		var chest := body.chest_belt_slot()
		var wrap := body.default_kind(chest)
		if not body.is_worn(chest) and (wrap != Binding.Kind.ROPE or body.can_equip_chest_rope()):
			choices.append(wrap)
		if not body.is_worn(Binding.CHASTITY):
			if not body.is_worn(&"vagina_outer"):
				choices.append(body.default_kind(&"vagina_outer"))
			if not body.is_worn(Binding.BEADS): choices.append(Binding.Kind.BEADS)
			if tier >= 2 and not body.is_worn(Binding.WAND): choices.append(Binding.Kind.WAND)
			if tier == 3 and not body.is_worn(Binding.INSERT): choices.append(Binding.Kind.INSERT_WAND)
			if body.egg_slots().size() < Binding.EGG_SLOTS.size():
				choices.append(Binding.Kind.VIBRATION_EGG)
		if choices.is_empty(): break
		var kind := choices[rng.randi_range(0, choices.size()-1)]
		if kind == Binding.Kind.BEADS:
			_equip_beads(body,rng)
		elif kind == Binding.Kind.INSERT_WAND:
			_roll_insert(body,rng)
		elif kind == Binding.Kind.WAND:
			body.equip_wand(tier)
		elif kind == Binding.Kind.VIBRATION_EGG:
			var sites := Binding.EGG_SITES.keys()
			body.equip_egg(sites[rng.randi_range(0, sites.size()-1)], tier)
		elif Binding.Traits.of(kind, "nipple_ring"):
			ring_added = true
			body.equip_binding(&"nipples", kind, false, false, tier == 2, tier == 3, _trap_fit(&"nipples"), tier)
		else:
			fit_trap_gear(body, &"vagina_outer" if Binding.Traits.of(kind, "crotch") > 0 else chest, rng)

	if body.is_worn(Binding.CHASTITY):
		body.add_lock(Binding.CHASTITY)
	else:
		body.equip_binding(Binding.CHASTITY, Binding.Kind.CHASTITY_BELT, false, true, tier == 2, tier == 3)

func _limb_pool(body: Body, rng: RandomNumberGenerator, projectile := false) -> Array:
	var pool := Body.LIMBS[0] + Body.LIMBS[1]
	for point in Binding.PALM_AND_FINGERS: pool.erase(point)
	# Keep sets that also cover the hands, including tape and sleeves.
	pool.append_array(_hand_points(body,rng,projectile))
	if projectile:
		pool.erase(&"sole")
		pool.erase(&"toes")
	return pool

func trip_wire(body: Body, rng: RandomNumberGenerator) -> void:
	var remaining := maxi(1,tier)
	var lock_next := tier==3
	for group in [[&"ankle"],[&"mid_calf",&"below_knee"],[&"above_knee",&"mid_thigh",&"thigh_root"]]:
		while not group.is_empty() and remaining>0:
			var point:StringName=group.pop_at(rng.randi_range(0,group.size()-1))
			if body.covered_for_tools(point):continue
			var old:=body.binding_at(point)
			if old and old.kind!=Binding.Kind.GARTER:continue
			if lock_next and point==&"ankle" and body.primary_family==Binding.Family.ROPE:
				# Rope itself has no lock. Draw a locking shackle.
				body.equip_binding(point,_ankle_shackle(rng),false,true,false,true,1.0)
			else:
				_fit_limb(body,point,rng,lock_next,false,true)
			if not body.is_worn(point):continue
			lock_next=false
			remaining-=1

func bind_trap(body: Body, rng: RandomNumberGenerator) -> void:
	# A full loadout can still be refastened. Preserve cuff types and never
	# replace a sleeve or reach through it to change a hidden piece.
	if value < 100 and Body.K9.front(body) != Body.K9.hind(body):
		K9.fit(body,self,rng)
		return
	var vacant: Array[StringName] = []
	var occupied: Array[StringName] = []
	var add_upper := _can_add_upper(body)
	if add_upper: vacant.append(Upper.WRIST_SLOT)
	for point: StringName in _limb_pool(body,rng):
		if Body.K9.blocks(body,point): continue
		if _upper_site(body,point) and (point != &"wrist" or add_upper): continue
		if body.covered_for_tools(point) or (point == &"toes" and body.wearing_heels): continue
		if body.is_worn(point) and body.binding_at(point).family == Binding.Family.CUFF: continue
		var pool := occupied if body.is_worn(point) and body.binding_at(point).kind != Binding.Kind.GARTER else vacant
		pool.append(point)
	if K9.eligible(body,value): vacant.append(K9.ENTRY)
	var remaining: int = trap.bindings
	while remaining > 0:
		var pool := vacant
		if pool.is_empty(): pool = occupied
		if pool.is_empty(): break
		var j := pool.find(Upper.WRIST_SLOT if body.primary_family == Binding.Family.ROPE else &"wrist")
		if K9.ENTRY in pool: j = -1
		var site: StringName = pool.pop_at(j if j >= 0 else rng.randi_range(0,pool.size()-1))
		if site == K9.ENTRY:
			if K9.eligible(body,value):
				K9.fit(body,self,rng)
				return
			continue
		var current := body.binding_at(site)
		if site == Upper.WRIST_SLOT:
			_fit_upper(body,rng,false,true)
		elif current and current.kind != Binding.Kind.GARTER:
			body.equip_binding(site, current.kind, false, true, tier == 2, tier == 3, _trap_fit(site))
		else:
			_fit_limb(body,site,rng,true,false,true)
			# A missed cuff roll over an existing wrist rope leaves this draw free.
			if not body.is_worn(site): continue
		remaining -= 1

func _ring_kind() -> Binding.Kind:
	return Binding.Kind.TENSION_RING if tier == 1 else Binding.Kind.VIBRATION_RING

func _equip_ring(body: Body, rng: RandomNumberGenerator = null) -> StringName:
	var kind := _ring_kind()
	# Fixed fittings omit the RNG to keep their preset.
	if rng and tier >= 2 and rng.randi_range(0,1) == 1: kind = Binding.Kind.BELL_RING
	if not body.can_fit_ring(kind): return &""
	body.equip_binding(&"nipples",kind,false,false,tier == 2,tier == 3,fit,tier)
	var worn := body.binding_at(&"nipples")
	return &"nipples" if worn and worn.kind == kind else &""

func _try_accessory(body: Body, rng: RandomNumberGenerator, other_available: bool, controlled := false, preserve := false) -> StringName:
	if tier == 0 or body.is_worn(Binding.SUIT_FRONT): return &""
	var ring := (not preserve or not body.nipple_rings) and body.can_fit_ring(_ring_kind())
	var accessible := controlled or not body.is_worn(Binding.CHASTITY)
	var egg: bool = accessible and loadout.limit > 0 and body.egg_slots().size() < loadout.limit
	var wand := accessible and tier >= 2 and not body.is_worn(Binding.WAND)
	var beads := accessible and not body.is_worn(Binding.BEADS)
	var insert := accessible and tier == 3 and not body.is_worn(Binding.INSERT)
	if not ring and not egg and not wand and not beads and not insert: return &""
	if other_available and rng.randi_range(0,99) >= loadout.accessory: return &""
	if insert and rng.randi_range(0,int(ring)+int(egg)+int(wand)+int(beads)) == 0:
		return Binding.INSERT if _roll_insert(body,rng,controlled) else &""
	if beads and rng.randi_range(0,int(ring)+int(egg)+int(wand)) == 0:
		return Binding.BEADS if _equip_beads(body,rng,controlled) else &""
	if wand and rng.randi_range(0,int(ring)+int(egg)) == 0:
		return Binding.WAND if body.equip_wand(tier,0,controlled) else &""
	if ring and (not egg or rng.randi_range(0,1) == 0): return _equip_ring(body,rng)
	var sites := Binding.EGG_SITES.keys()
	return body.equip_egg(sites[rng.randi_range(0,sites.size()-1)],tier,controlled)

func _addition_pool(body: Body, rng: RandomNumberGenerator, drone: bool, projectile: bool, field := false) -> Array:
	var controlled := not drone and not projectile and not field
	var straight := not field and not drone and sleeve_kind != -1
	var candidates := []
	var pool := _limb_pool(body,rng,projectile)
	var expanded := tier >= 2 or (tier == 1 and not projectile)
	if expanded: pool.append(&"vagina_outer")
	if tier >= 2: pool.append(body.chest_belt_slot())
	pool.append(&"mouth")
	if not drone: pool.append_array([&"neck", Binding.MUZZLE])
	if expanded: pool.append(&"eyes")
	if straight and not body.wearing_jacket() and not body.is_worn(Binding.SUIT_FRONT) and body.can_wear_armbinder():
		var sleeve := body.binding_at(&"armbinder")
		if not sleeve or ((sleeve.trait_of("sleeve") == 1 or sleeve.kind == Binding.Kind.JACKET) and sleeve_kind == Binding.Kind.REINFORCED_ARMBINDER):
			candidates.append([&"armbinder", sleeve_kind])
	var add_upper := (not field or (not body.upper_rope and not body.is_worn(&"armbinder"))) and _can_add_upper(body, false, straight)
	if add_upper:
		candidates.append([Upper.WRIST_SLOT, Binding.Kind.UPPER_ROPE])
	for point in pool:
		if Body.K9.blocks(body,point): continue
		if body.covered_for_tools(point) or (point == &"toes" and body.wearing_heels): continue
		if body.is_worn(point) and (field or body.binding_at(point).kind != Binding.Kind.GARTER): continue
		if not controlled and body.blocked_by_chastity(point): continue
		var standard := body.default_kind(point)
		if not _upper_site(body,point) and body.allows_kind(standard) and standard in body.sample_kinds(point):
			candidates.append([point, standard])
		elif point == &"wrist" and body.primary_family == Binding.Family.ROPE:
			if body.is_worn(Upper.WRIST_SLOT):
				if _roll_cuff(rng): candidates.append([point, Binding.Kind.HANDCUFFS])
			elif not add_upper:
				candidates.append([point, standard])
	return candidates

func field_add(body: Body, rng: RandomNumberGenerator, drone: bool, preferred: Array, accessory: bool, done: Dictionary) -> StringName:
	if accessory: return _try_accessory(body,rng,false,false,true)
	var candidates := _addition_pool(body,rng,drone,false,true).filter(func(row): return not done.has("add:" + str(row[0])))
	if not preferred.is_empty():
		var matching := candidates.filter(func(row): return row[0] in preferred)
		if not matching.is_empty(): candidates = matching
	if candidates.is_empty(): return &""
	var choice: Array = candidates[rng.randi_range(0,candidates.size()-1)]
	return _fit_choice(body,rng,choice,drone,false,uniform_grade,false,false)

func add_random(body: Body, rng: RandomNumberGenerator, drone: bool, lock_added:= false, projectile_grade:= 0, allow_k9 := true) -> StringName:
	if allow_k9 and value < 100 and Body.K9.front(body) != Body.K9.hind(body):
		return K9.fit(body,self,rng)
	var projectile := projectile_grade != 0
	var grade := projectile_grade if projectile else maxi(2,tier+1)
	var controlled := not drone and not projectile
	var straight := not drone and sleeve_kind != -1
	var candidates := _addition_pool(body,rng,drone,projectile)
	if allow_k9 and K9.eligible(body,value):
		candidates.append([K9.ENTRY,Binding.Kind.K9_FRONT])
	if not projectile:
		var accessory := _try_accessory(body, rng, not candidates.is_empty(),controlled)
		if accessory: return accessory
	if candidates.is_empty():
		# An inspection adds one item. Finish the inner layers first.
		if drone or value != 100 or body.is_worn(Binding.SUIT_FRONT) or not body.can_wear_suit(): return &""
		var sleeve := body.binding_at(&"armbinder")
		if not sleeve or sleeve.trait_of("sleeve") < 2: return &""
		candidates.append([Binding.SUIT_FRONT, Binding.Kind.LATEX_SUIT])
	var choice: Array = candidates[rng.randi_range(0,candidates.size()-1)]
	return _fit_choice(body,rng,choice,drone,lock_added,grade,controlled,straight)

func _fit_choice(body: Body, rng: RandomNumberGenerator, choice: Array, drone: bool, lock_added: bool, grade: int, controlled: bool, straight: bool) -> StringName:
	if choice[0] == K9.ENTRY: return K9.fit(body,self,rng)
	var point: StringName = choice[0]
	var kind: int = choice[1]
	if point == &"eyes": kind = _roll_mask(rng)
	if point == &"neck": kind = _roll_collar(rng)
	elif point == &"armbinder": kind = choose_sleeve(body,kind,rng,grade)
	if kind == Binding.Kind.UPPER_ROPE:
		return point if _fit_upper(body,rng,straight,false,grade) else &""
	if kind == Binding.Kind.HANDCUFFS:
		body.equip_binding(point, kind, false, true, false, false, 1.0)
		return point
	if _random_site(point):
		_fit_limb(body,point,rng,lock_added or tier == 3,false,false,grade)
		return point if body.is_worn(point) else &""
	var variant_gag := false
	if point == &"mouth":
		if tier < 2:
			if not drone and rng.randi_range(0,1) == 1:
				kind = _mouth_choice(1, rng)
			elif not drone:
				kind = _mouth_choice(2, rng)
		elif tier == 3 and not drone:
			kind = _mouth_choice(4, rng)
			variant_gag = kind == Binding.Kind.HARNESS_GAG
		else:
			variant_gag = tier == 3 or rng.randi_range(0,1) == 1
			if tier == 3 or not variant_gag: kind = Binding.Kind.HARNESS_GAG
			if tier == 2 and not drone and not variant_gag:
				kind = _mouth_choice(3, rng)
	body.equip_binding(point, kind, variant_gag, lock_added or tier == 3, grade == 3, grade == 4, fit, tier if kind == Binding.Kind.SHOCK_COLLAR else -1, false, controlled, rng)
	return point if body.is_worn(point) else &""

# 口部可选款里这一品级的，按槽位表次序等概率抽。
static func _mouth_choice(grade: int, rng: RandomNumberGenerator) -> Binding.Kind:
	var pool: Array = Binding.CHOICES_BY_SLOT[&"mouth"].filter(func(kind): return Binding.Traits.row(kind).grade == grade)
	if grade == 4:
		# The original deep harness shares the top pool without a separate kind.
		pool.append(Binding.Kind.HARNESS_GAG)
	return pool[rng.randi_range(0, pool.size() - 1)]
