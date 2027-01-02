extends RefCounted

const Rooms := preload("res://factory/rooms.gd")
const Keys := preload("res://factory/key_bindings.gd")

const Binding := preload("res://player/restraint.gd")
const Kind := Binding.Kind
const Method := Binding.Method
const Build := preload("res://player/talent_build.gd")
const Loot := preload("res://factory_loot.gd")
const Catalog := preload("res://items/catalog.gd")
const Vaults := preload("res://factory/vaults.gd")
const Remote := preload("res://items/remote.gd")
const Actor := preload("res://player/player.gd")
const Status := preload("res://player/status_effect.gd")
const Strip := preload("res://factory/status_strip.gd")
const Face := preload("res://factory/command_face.gd")
const Help := preload("res://factory/guide_help.gd")
const Skills := Build.Skills
const SecurityGuide := preload("res://factory/guide_security.gd")
enum Page { BINDINGS, ITEMS, SPELLS, EFFECTS, TRAITS, SKILLS, ENEMIES, TRAPS, HELP }
const PAGES := ["拘束具", "物品", "法术", "状态", "特质", "技能", "敌人", "陷阱", "帮助"]

# Keep fragments separate in the constant tables until the locale is known.
static func _description(value: Variant) -> String:
	if value is String: return String(TranslationServer.translate(value))
	var first := String(TranslationServer.translate(value[0]))
	if value[1] is int or value[1] is float: return first % value[1]
	return first + String(TranslationServer.translate(value[1]))

static func _list(values: PackedStringArray) -> String:
	var translated := PackedStringArray()
	for value in values: translated.append(TranslationServer.translate(value))
	return String(TranslationServer.translate("、")).join(translated)

static func entries(page: Page, touch := OS.has_feature("mobile")) -> Array:
	match page:
		Page.BINDINGS: return _bindings()
		Page.ITEMS: return _items()
		Page.SPELLS: return _spells(touch)
		Page.SKILLS: return _skills()
		Page.ENEMIES: return SecurityGuide.enemies()
		Page.TRAPS: return SecurityGuide.traps()
		Page.HELP: return Help.topics(touch)
		Page.TRAITS:
			var traits := []
			for i in Build.TRAITS.size():
				var stat: String = Build.NAMES[i / 2]
				var points := 5 * (i % 2 + 1)
				traits.append({"title":Build.TRAITS[i], "group":String(TranslationServer.translate("%s特质")) % TranslationServer.translate(stat),
					"icon":Strip.status_icon(Strip.first_trait + i),
					"facts":{"基础配点":String(TranslationServer.translate("%s %d 点")) % [TranslationServer.translate(stat),points], "解锁方式":"天赋配置"},
					"sections":{"效果":Build.trait_detail(i), "如何解锁":"只有基础配点计入解锁条件。"}})
			return traits
		_:
			var effects := []
			for i in Status.NAMES.size():
				var data: Array
				if i >= Status.FIRST_EFFECT:
					var rule: Dictionary = Status.Hypno.EFFECTS[Status.effect_ids[i - Status.FIRST_EFFECT]]
					var condition := "催眠值至少 %d 时抽中" % rule.level
					if rule.get("requires_visor", false): condition += "，需佩戴催眠眼罩"
					data = ["催眠", condition, rule.mechanic, "使用清醒之镜单独解除，或用清醒水晶、净心咒降低催眠值。"]
				else:
					data = EFFECTS[i]
				var sections := {"影响":_description(data[2])}
				if i == Status.Id.AFTERGLOW:
					sections["临时耐受"] = _tolerance_notes()
				sections["应对"] = data[3]
				effects.append({"title":Status.NAMES[i], "group":data[0], "icon":Strip.status_icon(i),
					"facts":{"出现条件":data[1]}, "sections":sections})
			return effects

static func _tolerance_notes() -> String:
	var lines := PackedStringArray([String(TranslationServer.translate("余韵期间再次高潮，恢复行动后获得 Ⅰ 级耐受。每次连续触发升 1 级，最高 Ⅲ 级。余韵结束后重置。"))])
	for level in range(1, Actor.Pleasure.TOLERANCE_REDUCTION.size()):
		var percent := roundi(Actor.Pleasure.TOLERANCE_REDUCTION[level] * 100)
		lines.append(String(TranslationServer.translate("%s　%d 秒　快感获取额外 -%d%%")) % [Strip.ToleranceRanks[level], int(Actor.Pleasure.TOLERANCE_SECONDS[level]), percent])
	lines.append(String(TranslationServer.translate("余韵先让快感增量减半，耐受再按当前等级降低。")))
	return "\n".join(lines)

const SHACKLE_NOTE := "钥匙、开锁术和撬锁工具都能开锁。镣铐开锁后自动脱落。"
const ROPE_NOTE := "切割伤害翻倍。紧勒时，完成整轮挣扎才会削减耐久。贴身后每段都能削减耐久。"
const CHEST_ROPE := ["胸部", "正面绳缚的大臂上侧和手肘上方两段都在时才能加装。任一段脱落，胸绳随之脱落。", "无法挣扎或滑脱。可切割，切割伤害翻倍。手够得到时也能直接解开。"]
static var BINDINGS := {
	Kind.K9_FRONT:["双臂", "K9 收押。双手无法使用道具。", "Plus 款挣扎或滑脱至 1 点耐久后，面向推车低位钩取下。有锁先解锁。"],
	Kind.K9_HIND:["双腿", "K9 收押。无法站立，足部无法使用道具。", "Plus 款挣扎或滑脱至 1 点耐久后，背对推车低位钩取下。有锁先解锁。"],
	Kind.K9_TAIL:["后庭", "K9 收押。占用一格震动装备栏。", "至少腾出一只手才能取下。"],
	Kind.ANAL_HOOK:["后庭内","需要项圈或腕绳，与拉珠互斥。链接时每消耗 2 点体力牵扯一次，断开后为 3 点。移动与换姿势时牵扯加倍。","链接装备受损时额外牵扯一次，解除一件使肛钩当前耐久减半。可挣扎、徒手取下或背对挂钩借力。取出时快感为同级整串拉珠的一半。"],
	Kind.BEADS:["后庭内","每消耗 3 点体力牵扯一次。耐久每降一格，牵扯减弱一成。","剩余颗数越少，所需力量越低。力量高出要求至少 5 点时，再拉一颗就会带出整串。也可背对挂钩，勾住拉环后向外移。中途脱钩需退回钩旁重新勾住。每颗快感另加后庭敏感度。"],
	Kind.INSERT_WAND:["小穴内","震动较强，牵扯较弱。每消耗 3 点体力牵扯一次。每次震动额外牵扯一次，低、中、高频分别为正常牵扯的 50%、65%、80%。","电量与四级震动棒相同。跳蛋不占此栏。取下前需先解开外层装备。"],
	Kind.CLASSIC_INSERT:["小穴内","震动较弱，牵扯较强。每消耗 3 点体力牵扯一次。每次震动额外牵扯一次，低、中、高频分别为正常牵扯的 50%、65%、80%。","电量与四级震动棒相同。跳蛋不占此栏。取下前需先解开外层装备。"],
	Kind.WAND:["小穴外部","最多佩戴一件，不占用其他装备位。电量是同级跳蛋的两倍。","解开大腿根的拘束具或取下腿环，震动棒会一起脱落。"],
	Kind.GARTER:["大腿根","提供两格收纳，行动不受影响。","用手存取。取下或替换腿环时，收纳的物品掉在脚边。"],
	Kind.VIBRATION_EGG:["后庭内、小穴内","两处合计最多 3 个。每个跳蛋独立运转，后庭每点敏感度使该处的震动快感提高 2.5%，小穴每点提高 5%。","先解开外层装备。双手自由时可逐个取下，取下不增加快感。"],
	Kind.BELL_RING:["乳头","走动、跳跃、攻击、换姿和挣扎都会响铃，引来敌人。4 级铃声提高一档。每消耗 3 点体力牵扯一次，3 级基础快感 +0.3，4 级 +0.5。","双臂自由时选中空手，点「按住铃铛」。用到这只手时会自动松开。双手自由时可取下。"],
	Kind.TENSION_RING:["乳头","每消耗 3 点体力，乳环牵扯 1 次，基础快感 +0.2。佩戴时获得「麻痒难耐」。","可与胸带共存，不能与其他乳环同戴。双手自由时可解开，取下时基础快感增加 2 点。"],
	Kind.VIBRATION_RING:["乳头","震动乳环每 90 秒启动一次。低、中、高档分别运行 48、60、72 秒。随机模式每轮重新选档。等级越高，电量上限越高。","震动乳环启动时打断读条。快感达到 50 后，高频震动也可能打断行动。双手自由时可解开，取下会增加快感。"],
	Kind.BELT:["手臂、手腕、胸部、大腿、小腿、脚踝", "绑住手臂会限制手部动作，绑住腿或脚踝会拖慢移动。", "皮带贴着尖角或螺丝时更容易挣脱。"],
	Kind.FINE_BELT:["手掌、手指、脚掌、脚趾", "手掌或手指被绑住时，无法用手施法。脚掌或脚趾被绑住时，走路更容易失去平衡。", "想恢复手部施法，手掌和手指都要解开。"],
	Kind.ROPE:["手臂、手腕、大腿、小腿、脚踝", "绑住手臂会限制手部动作，绑住腿或脚踝会拖慢移动。", ROPE_NOTE],
	Kind.FINE_ROPE:["手掌、手指、脚掌、脚趾", "手掌或手指被绑住时，无法用手施法。脚掌或脚趾被绑住时，走路更容易失去平衡。", ROPE_NOTE],
	Kind.UPPER_ROPE:["双肩、大臂、小臂、手腕", "正背两种绑法配成一套，每处耐久独立。\n箱式肩绳固定大臂上侧，日式前缚还固定手肘上方。日式后缚的肩绳固定小臂中间和手腕。三种背缚都可另加掌绳、指绳或胶带。\n站、坐、躺时，日式后缚的手能碰到大臂或小臂中部能碰到的地方。后手观音缚的手与双肩范围相同。这两种绑法下，手都够不到脚。", ["两侧肩绳都在时，受固定的部位不能滑脱。只剩一侧时，滑脱伤害减半。", ROPE_NOTE]],
	Kind.TAPE_SEPARATE:["手掌、手指", "左右手的胶带各有一条耐久，可分别挣脱或割断。", "双手共用一个道具栏，两侧胶带都脱落后恢复两个。"],
	Kind.TAPE_TOGETHER:["手掌、手指", "双手缠在一起，共用一条耐久。双手无法持物。", "可缠在其他手部拘束具外，位于单手套内。先挣脱或割断这层胶带，才能处理里面的装备。"],
	Kind.BELL_COLLAR:["颈部", [Status.IMPACT[Id.NECK_PRESSURE], "。行动会响铃，4 级铃声提高一档。"], "警戒达到 40 后可能配发。启用电击项圈时仅限 40～89。双臂自由时可用空手按住铃铛。与铃铛乳环同戴时取较响的一件。无锁可徒手取下，也可切断。"],
	Kind.SHOCK_COLLAR:["颈部", [Status.IMPACT[Id.NECK_PRESSURE], "。每隔 12～20 秒随机放电。奔跑和加速跳跃累计移动 3 秒也会放电，停下保留进度。开启「挣扎检测」后，挣扎和滑脱用力共用这段时间。"], "在「社区模组」中启用。两种电击可连续触发。一档每次耗电 15，扣 5 点体力，增加摔倒阈值的 10% 和 1 点基础快感。二、三档按 2、3 倍结算。遥控器可关机或升档。关机和断电保留压迫与附魔。无锁可徒手取下，也可切断。"],
	Kind.COLLAR:["颈部", [Status.IMPACT[Id.NECK_PRESSURE], "。可与呼吸不畅同时生效。"], "项圈不能挣扎或滑脱。无锁时可以徒手解开，也可以用切割降低耐久上限。"],
	Kind.HYPNO_VISOR:["眼部", "每 10 秒施加一次催眠。每点法力有 8% 概率抵抗，不影响视野或魔力控物。", "用清醒水晶或净心咒降低催眠值，解除暗示。"],
	Kind.BLINDFOLD:["眼部", "视野受限，无法使用魔力控物。马具款口部拘束会固定眼罩。", "眼罩不能靠挣扎取下。戴着马具款口部拘束时，主动滑脱眼罩的效果减半。"],
	Kind.CLOTH_GAG:["口部", ["无法用嘴携带道具。口部施法成功率 −%d%%。", Binding.Traits.of(Kind.CLOTH_GAG, "mouth_bound")], "取下白布口塞后，施法成功率恢复。"],
	Kind.MOUTH_PLUG:["口部", "内件装在口栓上时，效果与假阳具口球相同。", "锁只固定口栓本体。内件脱落后，口栓本体保留，效果与普通口球相同。"],
	Kind.HARNESS_PLUG:["口部", "眼罩的主动滑脱效果减半。内件装在口栓上时，效果与假阳具口球相同。", "锁只固定口栓本体。内件脱落后，口栓本体保留，效果与普通口球相同。"],
	Kind.PLUG_CORE:["口部", "内件不享受环境加成，也不单独计入紧缚奖励。", "口栓上锁时也能单独挣脱内件。使用挂钩时，对准内件的判定圈，勾住后回到地图，往外挪一小步。"],
	Kind.CLOTH_WAD:["口部", "无法用嘴携带道具。口部施法基础成功率 50%。", "呼吸不畅，体力恢复速度降低 40%，高潮声降为中声。取下后恢复。"],
	Kind.MUZZLE:["口部", "加装在马具口球上，等级随口球。松脱前体力恢复速度降低 40%，高潮声降为中声，松脱后恢复。与假阳具口球不叠加。", "紧勒时，口套和口球均无法挣扎。贴身、松脱、即将失效时，两者受到的挣扎伤害分别降低 75%、50%、25%。口套可切开，取下口球时一并脱落。"],
	Kind.X_GAG:["口部", ["无法用嘴携带道具。口部施法成功率 −%d%%。", Binding.Traits.of(Kind.X_GAG, "mouth_bound")], "撕下胶带后，施法成功率恢复。"],
	Kind.OPENER:["口部", "无法用嘴携带道具，口部施法受干扰。", ""],
	Kind.HARNESS_OPENER:["口部", "无法用嘴携带道具，口部施法受干扰。眼罩的主动滑脱效果减半。", ""],
	Kind.BIT_GAG:["口部", ["口部道具栏被封住。口部施法成功率 −%d%%。", Binding.Traits.of(Kind.BIT_GAG, "mouth_bound")], "松脱后仍会干扰施法，取下口衔即可恢复。"],
	Kind.HARNESS_BIT:["口部", ["眼罩的主动滑脱效果减半。口部道具栏被封住。口部施法成功率 −%d%%。", Binding.Traits.of(Kind.HARNESS_BIT, "mouth_bound")], "松脱后仍会干扰施法，取下口衔即可恢复。"],
	Kind.BALL_GAG:["口部", "口部道具栏被封住，口部施法受干扰。", ""],
	Kind.HARNESS_GAG:["口部", "口部道具栏被封住，口部施法受干扰。眼罩的主动滑脱效果减半。", ""],
	Kind.HANDCUFFS:["手腕", "基础力量 −1。手铐能和上身绳缚的腕绳同时佩戴。戴着手铐时，无法直接挣脱腕绳。", SHACKLE_NOTE],
	Kind.FINGER_CUFFS:["手指", "无法用手施法。双手共用一个道具栏，手掌也被绑住时无法用手持物。", SHACKLE_NOTE],
	Kind.SHORT_ANKLE_SHACKLES:["脚踝", "基础力量 −1。踝短镣使腿部束缚升至 2 级，双脚仍可分开。", SHACKLE_NOTE],
	Kind.ANKLE_STOCKS:["脚踝", "双脚并紧。移动速度、单次移动距离和转身速率降低 25%，移动消耗的体力增加 25%。", ["不能与两型全身拘束衣同穿。", SHACKLE_NOTE]],
	Kind.ANKLE_SHACKLES:["脚踝", "基础力量 −1。获得「脚踝紧并」。脚掌和脚趾都自由时，可以在跳跃和行走之间切换。", SHACKLE_NOTE],
	Kind.TOE_CUFFS:["脚趾", "脚趾并紧，足部动作受限。穿上高跟鞋时会移除趾铐。", "戴上即锁，开锁后直接脱落。不能靠挣扎或切割取下，可以润滑后滑脱。"],
	Kind.LEATHER_ANKLE_CUFFS:["脚踝", "戴上后自动上锁，腿部束缚升至 2 级。挣扎耐久超过初始值时，双脚会被绑在一起。", "耐久降回 100% 后，双脚可以分开。踝铐仍在，无法滑脱。"],
	Kind.LATEX_SUIT:["全身", "束住双臂、双手和双腿。脚踝紧并，脚掌和脚趾仍可活动。脱下后才能操作内层装备。", "前后颈的拉链可分别上锁。任选未上锁的一侧朝向挂钩，蹲下勾中位或坐下勾低位，再起身拉开。力量达到 10 时，也能站着勾高位，持续移动扯开。"],
	Kind.LATEX_SUIT_II:["全身", "从口部包到脚趾，自带高跟鞋效果，体力恢复速度降低 40%。脚趾拘束具可穿在衣内。", "用锐利的针或拘束盒掉落的锋利铁片刺破手腕、手掌或手指处。漏气后变为贴身，可挣扎或切割手部，无法滑脱。"],
	Kind.HIGH_HEELS:["足部 · 鞋履", "无法用脚拿道具。跳跃距离减半，换姿势的时间和每跳积累的摔倒值翻倍。", "无锁时可滑脱或解开。锁住后仍可切断。高跟鞋陷阱会取下脚掌和脚趾上的拘束具。收押时可在鞋外保留脚掌拘束。"],
	Kind.CHASTITY_BELT:["小穴外、后庭外", "戴上即锁。小穴和后庭不能加装装备，内部装备无法取出。外置震动棒的快感减半。", "先开锁，再用手解开。行动不便降至低或双臂自由时可操作。"],
	Kind.CROTCH_ROPE:["小穴外、后庭", "取出内部装备前需先解开。消耗体力时，刺激强度受敏感度和绳结松紧影响。", "双臂自由时可从任一部位解开。手掌和手指都能活动时可挣扎。可切断，不能滑脱。"],
	Kind.CROTCH_BELT:["小穴外、后庭", "取出内部装备前需先解开。消耗体力会触发刺激，强度受敏感度和皮带紧度影响。", "双臂自由时可从任一部位徒手解开。有锁先开锁。手掌和手指都能活动时可挣扎。可切断，不能滑脱。"],
	Kind.JACKET:["双肩至手指", "手腕皮带和加固皮带各有耐久。两条都在时，挣扎伤害减半。解开手腕皮带后，双手共用一格。", "面向挂钩，用胸下皮带借力。挣脱或切断两条皮带后脱下。"],
	Kind.JACKET_BAND:["大臂上侧、双肩", "手腕皮带还在时，挣扎伤害减半。", "面向挂钩，用双肩或胸侧的皮带借力。可挣扎或切割。"],
	Kind.ARMBINDER:["大臂上侧至手指、双肩", "双臂完全受限。单手套里的拘束具仍然生效，遮住的部位无法使用道具或借力。", "背对挂钩可拉开未上锁的拉链。也可以先卸肩带再滑脱。肩带或单手套即将失效时可直接滑脱。"],
	Kind.PRAYER_BAG:["大臂至手指、双肩", "绳缚局限定。袋内保留后手观音缚和手部拘束。", "袋身没有拉链。卸下大臂加固带后，背对挂钩勾住袋身即可脱下。袋身上锁时需先开锁。"],
	Kind.PRAYER_ARMBINDER:["大臂至手指、双肩", "皮革局限定。肩带属于内层单手套，可提前解开。", "外袋没有拉链。卸下大臂加固带，袋身有锁时先开锁。背对挂钩勾住袋身，脱袋后再解普通单手套。"],
	Kind.REINFORCED_ARMBINDER:["大臂上侧至手指、双肩", "大臂和手腕各有一条加固带。这两处的挣扎伤害减半，单手套本身不受影响。", "先松挣扎耐久剩余比例较高的加固带，它决定滑脱耐久下限。拉链拉开后，还需解除大臂加固带才能脱下。"],
	Kind.SHOULDER_STRAP:["左肩、右肩", "卸下一侧肩带，另一侧也会脱落。单手套仍需单独取下。", "肩带不能挣扎或徒手解开。切割或润滑后可尝试滑脱，也可以直接切断。"],
	Kind.REINFORCEMENT_BELT:["大臂上侧、手腕", "大臂加固带不能滑脱。腕带滑脱时灵巧按 0 计算。加固带和它覆盖的部位受到的挣扎伤害减半。", "选带 ★ 的部位挣扎。腕带的挣扎或滑脱耐久降到一半时，可以尝试滑脱。"]
}

# 图鉴里固定列出这几个品级的种类；0 表示默认品级。
const GUIDE_LEVELS := {Kind.ARMBINDER: [2,3,4], Kind.REINFORCED_ARMBINDER: [2,3,4], Kind.PRAYER_ARMBINDER: [2,3,4], Kind.PRAYER_BAG: [2,3,4], Kind.REINFORCEMENT_BELT: [2,3,4], Kind.SHOULDER_STRAP: [2,3,4], Kind.UPPER_ROPE: [2,3,4], Kind.VIBRATION_RING: [2,3,4], Kind.VIBRATION_EGG: [2,3,4], Kind.HYPNO_VISOR: [2,3,4], Kind.BLINDFOLD: [2,3,4], Kind.HIGH_HEELS: [2,3,4], Kind.K9_TAIL: [2,3,4], Kind.BELL_RING: [0,4], Kind.WAND: [0,4]}

static func _bindings() -> Array:
	var result := []
	for kind in BINDINGS:
		var options := [Binding.new(kind)]
		if Binding.Traits.of(kind, "k9_paw"):
			for spec in [Binding.K9Catalog.LIGHT,Binding.K9Catalog.PLUS]:
				options.append(Binding.new(kind,0,false,spec))
		elif Binding.Traits.of(kind, "pull_out"):
			options.clear()
			for size_level in Binding.BEAD_SIZES: options.append(Binding.new(kind,size_level))
		elif not GUIDE_LEVELS.get(kind, []).is_empty():
			options = GUIDE_LEVELS[kind].map(func(level): return Binding.new(kind, level))
		elif Binding.Traits.of(kind, "upgradable"):
			var blue := Binding.new(kind)
			blue.navy = true
			options.append_array([Binding.new(kind, 0, true), blue])
		result.append(_binding_entry(options))
		if kind == Kind.ROPE:
			var wraps := []
			for rope: Binding in options:
				var wrap := Binding.new(kind, rope.level)
				wrap.is_chest_rope = true
				wraps.append(wrap)
			result.append(_binding_entry(wraps))
		if Binding.Traits.row(kind).has("dildo_name"):
			var variant := Binding.new(kind)
			variant.dildo_gag = true
			result.append(_binding_entry([variant]))
	return result

static func _binding_entry(options: Array) -> Dictionary:
	var base: Binding = options[0]
	var data: Array = CHEST_ROPE if base.is_chest_rope else BINDINGS[base.kind]
	var impact := _description(data[1])
	if base.kind == Kind.UPPER_ROPE:
		impact += String(TranslationServer.translate("\n后手观音缚还剩任一段背绳时，")) + Binding.Upper.prayer_effect_text() + String(TranslationServer.translate("只影响无支撑时跳跃落地和蹲起的摔倒积蓄，以及有读条的换姿。多段背绳不叠加。"))
	var note := _description(data[2])
	if base.trait_of("ball") or (base.trait_of("keeps_mouth") and not base.trait_of("plug_socket")):
		note = "呼吸不畅，体力恢复速度降低 40%。高潮声降为中声，摔倒声不变。起初无法用嘴施法。挣扎或滑脱达到「松脱」后，口部施法的基础成功率为 25%。" if base.dildo_gag else "口部施法的基础成功率为 50%。若也能用手施法，会自动选成功率更高的方式。"
	var names := PackedStringArray()
	for binding: Binding in options:
		names.append(binding.display_name)
	if base.is_chest_rope or base.kind == Kind.BELT: names.append("乳头 乳头外侧")
	if base.trait_of("plain_tie") == 2 and not base.is_chest_rope:
		names.append("大臂 小臂 手肘 膝盖 腿根")
	if base.family == Binding.Family.ROPE:
		names.append("绳索 绳缚")
	return {"title":base.display_name, "group":data[0], "variants":options, "keywords":" ".join(names),
		"facts":binding_facts(base), "sections":{"佩戴影响":impact, "注意事项":note}}

static func binding_facts(binding: Binding) -> Dictionary:
	var methods := PackedStringArray()
	if binding.allows(Method.STRUGGLE): methods.append("挣扎")
	if binding.trait_of("slip_track") > 0: methods.append("滑脱（仅腕带）" if binding.kind == Kind.REINFORCEMENT_BELT else "滑脱")
	if binding.trait_of("hand_fastening") and binding.kind != Kind.WAND: methods.append("解开")
	if binding.allows(Method.CUT): methods.append("切割")
	if binding.has_lock: methods.append("开锁")
	if binding.kind == Kind.CHASTITY_BELT: methods = PackedStringArray(["开锁后徒手解开"])
	if binding.kind == Kind.LATEX_SUIT_II: methods.append("刺破手部后挣扎或切割")
	if binding.trait_of("zipper"): methods.append("挂钩拉开拉链")
	if binding.kind == Kind.WAND: methods.append("取下腿环或大腿根拘束具")
	if binding.trait_of("prayer_sleeve"): methods.append("挂钩脱袋")
	if binding.kind == Kind.PLUG_CORE: methods.append("挂钩勾出")
	if binding.k9_spec == Binding.K9Catalog.PLUS: methods = PackedStringArray(["挣扎或滑脱至 1 点，再用低位钩"])
	var facts := {"等级":TranslationServer.translate("%d 级") % binding.level if binding.level else "无等级",
		"锁扣":"戴上即锁" if binding.has_lock else ("可上锁" if binding.trait_of("lockable") > 0 else "不可上锁")}
	if binding.kind == Kind.LATEX_SUIT: facts["锁扣"] = "前后拉链各可上锁"
	if binding.trait_of("pull_out"):
		facts["满耐久所需力量"] = str(binding.bead_strength())
		facts["每颗基础快感" if binding.kind==Kind.BEADS else "取出基础快感"] = str(Binding.BEAD_SIZES[binding.level].gain * (1 if binding.kind==Kind.BEADS else 5))
	if binding.motor:
		facts["电量上限"] = str(int(binding.motor.capacity))
	elif binding.trait_of("pull_out") or (not binding.trait_of("accessory") and binding.family != Binding.Family.CUFF and not binding.trait_of("full_suit")):
		facts["初始耐久"] = str(int(binding.initial_for(Method.STRUGGLE)))
	if binding.shock:
		facts["电量上限"] = str(int(binding.shock.capacity))
	if binding.trait_of("slip_track"):
		facts["滑脱耐久"] = str(int(binding.initial_for(Method.SLIP)))
	facts["解除方式"] = _list(methods)
	return facts

static func _item(item: Loot.Item, group: String, facts: Dictionary, sections: Dictionary) -> Dictionary:
	facts["稀有度"] = item.rarity_label()
	return {"title":item.display_name, "group":group, "icon":item.icon, "item":item,
		"facts":facts, "sections":sections}

static func _items() -> Array:
	var result := []
	for id: StringName in Catalog.ids("paper"):
		var file := Catalog.make(id)
		var sections := {"常见位置":_list(file.stock_rooms),"结算":"混放的资料按各自的经验值结算。"}
		if id == &"shift": sections["交接"] = "监控室钥匙卡在旧工具间以外时，记录开局存放的房间。"
		result.append(_item(file,"资料",{"撤离经验":TranslationServer.translate("%d 点") % file.tier,"收纳":"资料可混放"},
			sections))
	for skill: StringName in Catalog.RECORDINGS:
		var video := Catalog.recording(skill,1)
		var goals := Skills.thresholds(skill)
		result.append(_item(video,"音像",{"技能":Catalog.RECORDINGS[skill],"技能栏":String(TranslationServer.translate("%d 栏")) % Skills.COST[skill]},
			{"用途":"带出录像带后，学习或升级对应技能。","收纳":"同品质录像带每格最多放 3 盘。","累计带出":String(TranslationServer.translate("1 级　%d 盘　　2 级　%d 盘　　3 级　%d 盘")) % goals}))
	var keys := []
	for spec in [
		[Catalog.key_for("房门",&"room_"),"房门","房间名对应门上的标记。不同房间的钥匙不能通用。","每个房间只有一把钥匙，开局放在其他房间的箱柜里。"],
		[Catalog.key_for("保险柜",&"safe_"),"保险柜","钥匙名称和保险柜一一对应。","开局放在其他房间的箱柜里。"],
		[Catalog.BindingKey,"普通拘束具锁","开锁后钥匙消耗。金属铐具会直接脱落，其他拘束具仍需解除。","箱柜内可找到。每轮无人机、拘束盒首次停机时有 80% 几率掉落。"],
		[Catalog.make(&"master_key"),"房门、保险柜、拘束具","开锁后消耗。刷卡门需要对应的钥匙卡。","每轮无人机、拘束盒首次停机时有 20% 几率掉落。铁男必定掉落。"],
		[Vaults.card(Rooms.MONITOR),"监控室电子保险箱","查看卡上的四位密码，在箱前输入。","警戒达到 40 后，击败带金色菱形标记的精英无人机。"],
		[Vaults.card(Rooms.ARCHIVE),"档案室电子保险箱","查看卡上的四位密码，在箱前输入。","警戒达到 40 后，击败带金色菱形标记的精英拘束盒。"],
		[Catalog.Card,"门禁","钥匙卡只对应卡面所写的门。离开基地需要找到基地大门钥匙卡。","基地大门钥匙卡在监控室的普通保险柜里。击败铁男时，若卡还在柜内，会随铁男掉落。其他门卡在别处的箱柜里。"]
	]:
		var key: Loot.Item = spec[0]
		var entry := _item(key,"钥匙",{"对应目标":spec[1],"使用次数":"不限" if key.reusable else str(key.maximum_uses)},
			{"用途":spec[2],"查找范围":spec[3]})
		if key.stackable(): entry.facts["每叠上限"] = str(key.key_limit())
		if key == Catalog.Card: entry.title = "门禁钥匙卡"
		keys.append(entry)
	for id: StringName in Catalog.ids("tool"):
		var item := Catalog.make(id)
		var role := "切割"
		var text := "降低可切割拘束具的耐久上限。上限降到 0 时，拘束具脱落。"
		if item.use_method == Method.OIL:
			role = "润滑"
			text = "降低滑脱耐久上限，接下来 3 次有效滑脱的伤害翻倍。没有滑脱条的拘束具无法润滑。"
		elif item.use_method == Method.PICK:
			role = "撬锁"
			text = "钥匙移到蓝条上时按一下，每段按一次。锁的等级越高，蓝条越多、越短。灵巧能加长蓝条，快感会让钥匙移动得更快。第 3 次失误时撬锁失败。成功或失败都消耗 1 点耐久。「巧手」使耐久上限 +1。"
		var facts := {"使用次数":String(TranslationServer.translate("%d 次")) % item.maximum_uses}
		if item.effect_fraction > 0: facts["基础效果"] = "%d%%" % roundi(item.effect_fraction * 100)
		result.append(_item(item,String(TranslationServer.translate("道具 · ")) + String(TranslationServer.translate(role)),facts,{"用途":text,"常见位置":_list(item.stock_rooms)}))
	for rarity in [Loot.Item.Rarity.UNCOMMON,Loot.Item.Rarity.RARE]:
		var shard := Catalog.shard(rarity)
		var enemy := "无人机" if rarity == Loot.Item.Rarity.UNCOMMON else "拘束盒"
		result.append(_item(shard,"道具 · 切割",{"使用次数":"1 次","堆叠":"最多 3 片"},
			{"用途":shard.inspection_note,"获取":String(TranslationServer.translate("每次击毁%s掉落 1 片。")) % TranslationServer.translate(enemy)}))
	result.append(_item(Catalog.make(&"needle"),"道具 · 刺破",{"使用次数":"缝纫台的针不限次数，「早有准备」赠送的针只能用一次。"},{"用途":"针可固定在墙缝。对准Ⅱ型拘束衣的手腕、手掌或手指刺破，漏气后可挣扎或切割。","常见位置":"束具加工间 · 缝纫台"}))
	var knife := Actor.make_magic_knife()
	result.append(_item(knife,"道具 · 切割",{"使用次数":String(TranslationServer.translate("%d 次")) % knife.maximum_uses},
		{"用途":String(TranslationServer.translate("切割效果与锋利的小刀相同。强化魔力刃 1、2 级时，每把分别可用 %d、%d 次。")) % [Skills.blade_uses(1), Skills.blade_uses(2)],"获取":"施放魔力刃后在身边拾取，最多同时存在两把，被收走后消失。强化 3 级改为直接切割。"}))
	for rare in [false,true]:
		var remote:=Remote.new(rare)
		result.append(_item(remote,"道具",{"使用次数":"不限","冷却":TranslationServer.translate("%d 秒") % remote.COOLDOWN},{"用途":remote.inspection_note}))
	for id: StringName in Catalog.FIELD_ITEMS:
		var tool := Catalog.make(id)
		var facts := {"每局上限":"1 件"} if Catalog.once(id) else {}
		if Catalog.once(id) and tool.rarity == Actor.Item.Rarity.RARE:
			facts["结算"] = String(TranslationServer.translate("基础奖励 %d 枚魔法币")) % Build.Progress.Pool.RATES[2]
		result.append(_item(tool,"道具",facts,{"用途":tool.inspection_note}))
	for id: StringName in Catalog.RELICS:
		var passive := Catalog.make(id)
		var facts := {"每局上限":"1 件"}
		if passive.rarity == Actor.Item.Rarity.RARE:
			facts["结算"] = String(TranslationServer.translate("基础奖励 %d 枚魔法币")) % Build.Progress.Pool.RATES[2]
		result.append(_item(passive,"道具 · 随身",facts,{"用途":passive.inspection_note,"携带":"放入空间背包后暂停生效。"}))
	var garter := Catalog.make(&"garter")
	result.append(_item(garter,"道具 · 穿戴",{"部位":"大腿根","收纳":"2 格"},{"用途":"大腿根空着时可用手戴上腿环。取下或替换时，收纳的物品会掉在脚边。"}))
	var capsule := Catalog.make(&"capsule")
	result.append(_item(capsule,"道具 · 投掷",{"使用次数":"1 次"},{"用途":capsule.inspection_note}))
	result.append_array(keys)
	return result

static func _skills() -> Array:
	var entries := []
	for group in Skills.GROUPS.size():
		for id: StringName in Skills.GROUPS[group]:
			var facts := {"技能栏":String(TranslationServer.translate("%d 栏")) % Skills.COST[id] if Skills.COST[id] else "解锁后自动生效",
				"累计录像带":String(TranslationServer.translate("%d / %d / %d 盘")) % Skills.thresholds(id)}
			if id in Skills.STACKING: facts["升级方式"] = "保留低等级效果"
			var sections := {}
			if id == &"breath": sections["基础效果"] = "未堵嘴时，体力恢复 +25%。"
			elif id == &"blade": sections["生效条件"] = "携带「魔力刃」时生效。"
			elif id == &"miracle": sections["习得"] = SecurityGuide.iron_reward() + String(TranslationServer.translate("首次解锁时立即变身。"))
			elif id == &"pyramid": sections["保留规则"] = "收押时只保留可用随身栏中的物品。空间背包按栏计数，空栏不计，同一栏的物品一起带走。"
			elif Skills.CONTEXT.has(id): sections["生效条件"] = Skills.CONTEXT[id]
			for level in range(1,4):
				sections[String(TranslationServer.translate("%d 级")) % level] = Skills.rank_effect(id,level)
			entries.append({"title":Skills.NAMES[id],"group":["普通技能","罕见技能","稀有技能"][group],
				"icon":Strip.status_icon(Strip.first_skill + Strip.skill_ids.find(id)), "facts":facts,"sections":sections})
	return entries

static func _spells(touch: bool) -> Array:
	var result := []
	for spell: Actor.Spell in Build.SPELLS:
		var basic := spell in Build.BASICS
		var entry := {"title":spell.resource_name, "group":"基础法术" if basic else "选配法术",
			"icon":Face.spell_texture(spell),
			"facts":{"魔力消耗":TranslationServer.translate("%s 点") % Actor.Spell.number_text(spell.mana_cost),"冷却":(String(TranslationServer.translate(spell.cooldown_after)) + " " if spell.cooldown_after else "") + (String(TranslationServer.translate("%s 秒")) % str(spell.cooldown)),"施法部位":spell.required_parts_text(),
			"法术栏":String(TranslationServer.translate("%d 栏")) % spell.slot_cost if spell.slot_cost else "不占用",
			"移动施法":"瞬发" if spell.instant else String(TranslationServer.translate("移速 %d%%")) % roundi(Actor.Spell.CHANT_MOVE_FACTOR * 100)},
			"sections":{"效果":spell.text(spell.hint), "习得":"开局自带。" if basic else "在「天赋与法术」中选配。"}}
		if spell == Actor.PERCEPTION:
			entry.sections["效果"] = String(TranslationServer.translate(entry.sections["效果"])) + ( String(TranslationServer.translate("点标记查看详情。")) if touch else String(TranslationServer.translate("按 %s 切换目标。")) % Keys.label(&"cycle_findings"))
		elif spell == Actor.BOLT:
			entry.sections["瞄准"] = (String(TranslationServer.translate("按住图标拖动瞄准。")) if touch else String(TranslationServer.translate("右键点敌人可追踪。站定蓄力时，移动鼠标可原地转身瞄准。"))) + String(TranslationServer.translate("默认瞄准前方 180°。魔法弹精通 3 级可向任意方向瞄准。法力达到 5 点时可点按瞬发。"))
		elif spell == Build.BLADE:
			entry.sections["强化魔力刃"] = String(TranslationServer.translate("1、2 级时每把可切割 %d、%d 次。3 级消耗 %d 点魔力，直接获得 %d 次切割，用完才能再次施放。")) % [Skills.blade_uses(1), Skills.blade_uses(2), spell.mana_cost * Skills.DIRECT_BLADE_COST, Skills.blade_uses(3)]
		elif spell == Build.BLINK:
			entry.sections["闪烁匕首"] = String(TranslationServer.translate("随身携带时冷却缩短到 %d 秒。闪现就绪时受伤或被戴上拘束具，禁用 %d 秒。再次命中会刷新禁用时间。")) % [Actor.DAGGER_COOLDOWN, Actor.HIT_LOCK_SECONDS]
		result.append(entry)
	result.append({"title":"魔力控物", "group":"基础能力", "icon":Face.symbol_texture(&"telekinesis"),
		"facts":{"施法部位":"眼部","冷却":TranslationServer.translate("%d 秒") % Actor.CONTROL_COOLDOWN,"魔力消耗":"随距离增加","法术栏":"不占用"},
		"sections":{"效果":"开启「控物」后，可将物品拖到道具栏，或把工具拖到部位、装备上。将随身工具拖到空墙缝即可安装。","移动物品":"把地上的物品拖到视野内的空地，松手放下。途中不能穿过障碍物，按物品移动的距离消耗魔力。","使用条件":"眼部必须自由。隔空取物和移动物品每 0.6 米消耗 1 点魔力，不足 0.6 米按 1 点算。直接用随身工具消耗 1 点，背包内的工具额外消耗 5 点。腿环里的物品要先用手取出。"}})
	return result

const Id := Status.Id
const EFFECTS := {
	Id.HYPNOSIS:["催眠","被施加催眠后积累",Status.IMPACT[Id.HYPNOSIS],"达到 20、60、100 时逐级开放暗示。再次受到催眠才有机会获得暗示。"],
	Id.NECK_PRESSURE:["体力","皮革项圈、铃铛项圈或电击项圈处于紧勒、贴身状态",[Status.IMPACT[Id.NECK_PRESSURE], "。可与假阳具口球的呼吸不畅同时生效。"],"切割至松脱，或取下项圈。"],
	Id.BREATHLESS:["体力","戴着假阳具口球、布团、口栓内件、Ⅱ型全身拘束衣或尚未松脱的口套",[Status.IMPACT[Id.BREATHLESS], "，多件不叠加。"],"口套松脱后不再影响呼吸，其他装备需取下。"],
	Id.GAG:["口部","口部被拘束",[Status.IMPACT[Id.GAG], "。"],"改用手部或足部栏。"],
	Id.INTERFERENCE:["施法","口部被拘束","Ⅱ型全身拘束衣封住口部施法。口衔、X形胶带堵嘴、白布口塞、布团、口栓、口球和开口器只干扰口部施法。","取下口部拘束具后恢复。"],
	Id.LEG_LOW:["腿部","大腿被绑住",[Status.IMPACT[Id.LEG_LOW], "。"],"解开大腿上的拘束具。"],
	Id.LEG_HIGH:["腿部","小腿被绑，或戴着皮革踝铐、踝短镣",[Status.IMPACT[Id.LEG_HIGH], "。"],"先解开小腿拘束具或踝铐。"],
	Id.ANKLE:["足部","脚踝被并紧",[Status.IMPACT[Id.ANKLE], "。"],"皮革踝铐的挣扎耐久降到 100% 时，双脚就能分开。"],
	Id.SOLE:["足部","脚掌被绑住",[Status.IMPACT[Id.SOLE], "。"],"解除脚掌上的拘束具。高跟鞋外也可能有脚掌带。"],
	Id.TOES:["足部","脚趾被绑住",[Status.IMPACT[Id.TOES], "。"],"查看脚趾上的拘束具。趾铐可以开锁，细带可以挣扎。"],
	Id.LEGS_BOUND:["腿部","大腿、小腿和足部都受限",[Status.IMPACT[Id.LEGS_BOUND], "。"],"先解除其中一组的限制，再尝试换姿。"],
	Id.ARM_LOW:["手臂","大臂被绑住",[Status.IMPACT[Id.ARM_LOW], "。"],"查看大臂上侧和手肘上方。"],
	Id.ARM_HIGH:["手臂","小臂受限或戴着单手套",[Status.IMPACT[Id.ARM_HIGH], "。"],"检查小臂和单手套。手臂受限时，可以靠墙借力起身。"],
	Id.WRIST:["手部","手腕被固定",[Status.IMPACT[Id.WRIST], "。"],"腕绳外有手铐时，先开锁。"],
	Id.PALM:["手部","手掌受限",[Status.IMPACT[Id.PALM], "。"],"检查掌部和覆盖手掌的单手套。"],
	Id.FINGERS:["手部","手指受限",[Status.IMPACT[Id.FINGERS], "。"],"先恢复手指活动，再检查手掌是否也受限。"],
	Id.ARMS_BOUND:["手臂","前臂和手部同时受限",[Status.IMPACT[Id.ARMS_BOUND], "。"],"戴着单手套时，选带 ★ 的部位挣扎。"],
	Id.BLINDFOLD:["眼部","戴着眼罩",[Status.IMPACT[Id.BLINDFOLD], "。"],"检查眼罩是否被马具固定。"],
	Id.EXHAUSTED:["体力","体力耗尽",[Status.IMPACT[Id.EXHAUSTED], "。"],"体力超过上限的一半时解除力竭，恢复正常移速和加速能力。"],
	Id.SAGE:["魔法","装备 3 级「性爱魔法？」后达到高潮",[Status.IMPACT[Id.SAGE], "。上限 1 层。"],"法术生效后消耗。取消施法或失去目标时保留。"],
	Id.AROUSAL:["快感","快感超过 50%","力量和灵巧各降 1 点。快感达到上限的 60%、70%、80%、90% 时各再降 1 点。未装备「性爱魔法？」时，施法成功率也会下降。","暂停会增加快感的动作，或施放净心咒。"],
	Id.CLIMAX:["快感","快感达到上限","基础持续 5 秒，期间无法行动。快感默认清零，选择「余温」后保留上限的 10% 或 20%。","指针进入绿区时按一下，忍住后只发出小声。口球和累计次数会增加难度。出现「忍不住了」时次数清零。"],
	Id.AFTERGLOW:["快感","高潮结束","基础持续 30 秒。超出快感上限的比例越高，高潮和余韵持续越久。快感增量、体力上限、移速和体术伤害减半，体术攻击间隔 +50%。","余韵期间，坐着或躺着挪动同样的距离不会额外消耗体力。"],
	Id.CORNER:["环境","部位接触尖锐角落",["接触部位挣扎时力量 +%d。", Actor.CORNER_STRENGTH],"贴住桌角、床角或能承力的方棱拉手。"],
	Id.OIL:["道具","拘束具已润滑","接下来 3 次有效滑脱的伤害翻倍。","选中润滑过的拘束具，点状态图标查看剩余次数。"],
	Id.ENERGY:["道具","喝下能量饮料",Status.IMPACT[Id.ENERGY],"持续 40 秒，再次饮用会刷新时间。"],
	Id.BRACED:["环境","身体靠墙",[Status.IMPACT[Id.BRACED], "。"],"贴墙可清空摔倒值。"],
	Id.SCREW:["环境","部位接触凸出的螺丝",["接触部位挣扎时力量 +%d。", Actor.SCREW_STRENGTH],"调整姿势，让目标部位接触低处的检修盖。"],
	Id.ROUGH:["环境","装备贴住固定粗面",Status.IMPACT[Id.ROUGH],"贴住装配台的花纹钢板或封箱台的齿边，再选择挣扎。"],
	Id.FRICTION:["环境","装备压住防滑面",Status.IMPACT[Id.FRICTION],"地垫需要贴地，侧面护边按实际高度判定。在自宅也能贴墙或借助沙发。"],
	Id.LIP:["环境","装备的扣头、卷边或绳结抵住挡边",Status.IMPACT[Id.LIP],"货架和档案架有不同高度的挡边。滑脱只取最高加成，挂钩借力时不叠加。"],
	Id.WET:["环境","外层绳段沾水",Status.IMPACT[Id.WET],"离水 60 秒后恢复。重新沾水会刷新这段绳索的时间。"],
	Id.TINGLE:["装备","佩戴普通乳环、铃铛乳环或震动乳环","乳头敏感度每点使快感自然消退速度降低 10%。","取下乳环后消失。"],
	Id.OVERDRIVE:["陷阱","踩中震动陷阱","所有震动装备充满电，连续高档运行，不耗电，无法遥控。","持续 60 秒，中警戒 75 秒，高警戒 90 秒。再次触发时刷新，剩余时间较长则保留。"],
	Id.MARK:["陷阱","踩中淫纹陷阱或选择「永久淫纹」","选择「永久淫纹」时整局生效。快感增量 ×1.5。陷阱基础时长为 10 分钟，中警戒 12 分钟，高警戒 15 分钟。「纹印残留」可延长时长。","再次触发时刷新，剩余时间较长则保留。倍率不叠加。"],
	Id.THIN_HOOK:["环境","拉开拉链或借力滑脱","勾住拉链后站起，低位也可以沿车边挪动。肩带和肩绳正反面都能勾。仰躺时可用脚趾或脚掌勾住中、低位挂钩。借力时更容易滑脱，挣扎和滑脱伤害翻倍。想松开就选「脱钩」，拉链保持关闭。","杂物间和休息室的墙上有中位或高位挂钩，走廊推车上有低位挂钩。"]
}
