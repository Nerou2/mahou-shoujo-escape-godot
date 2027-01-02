extends RefCounted

const Terms := preload("res://factory/terms.gd")
const Alert := preload("res://factory/alert_rules.gd")
const Patrol := preload("res://factory/patrol.gd")
const Move := preload("res://factory/patrol_move.gd")
const Security := preload("res://factory/security.gd")
const Turret := preload("res://factory/restraint_turret.gd")
const Iron := preload("res://factory/iron.gd")
const Vaults := preload("res://factory/vaults.gd")
const Progress := preload("res://player/escape_progress.gd")
const FloorTraps := preload("res://factory/floor_traps.gd")
const Lines := preload("res://factory/line_traps.gd")
const Arm := preload("res://factory/capture_arm.gd")
const Gate := preload("res://factory/alarm_gate.gd")
const Gear := preload("res://factory/gear_marks.gd")
const Strip := preload("res://factory/status_strip.gd")
const Devices := preload("res://factory/art/guide_devices.svg")
const Kind := FloorTraps.Kind
const BANDS := [0,20,40,70,90,100]

static func iron_reward() -> String:
	return String(TranslationServer.translate("每局首次击败铁男获得 %.1f 枚魔法币和 1 盘「变身」录像带。零头攒满 1 枚自动到账。技能满级后，录像带换成 1 枚稀有碎片。读档重打不重复发放。")) % Progress.IRON_INCOME

static func _icon(column: int) -> AtlasTexture:
	var icon := AtlasTexture.new()
	icon.atlas = Devices
	icon.region = Rect2(column*128,0,128,128)
	return icon

# Only the manual's preview changes when a different alert band is selected.
static func enemies() -> Array:
	var entries := []
	for elite in [false,true]:
		for kind in [Patrol.Kind.DRONE,Patrol.Kind.BOX]:
			entries.append(_patrol(kind,elite))
	var turret := {"title":"拘束具炮台","group":"固定防御","keywords":"大炮 炮弹 哨塔",
		"icon":Turret.Art,"facts":{"生命":str(Turret.HEALTH)},"bands":{},
		"sections":{
			"躲避":"炮台在视野外也能锁定你。黄线转红后横向移动，关门、躲到掩体后或隐身可打断瞄准。",
			"拦截":"红、黑、蓝弹分别对应 2、3、4 级拘束具。波动拳能抵消 1 发，强化后能抵消 2 发。",
			"部署":String(TranslationServer.translate("初始 %d 座，警戒首次达到 20、40 时各增设 1 座。降档后保留。击毁后警戒 +4，本局不再维修。")) % Turret.BASE_COUNT}}
	for i in BANDS.size():
		var limits: Vector2i = Alert.TURRET_THRESHOLDS[i]
		turret.bands[BANDS[i]] = {
			"射程":String(TranslationServer.translate("%s 米")) % String.num(Turret.range_at(BANDS[i])/Patrol.UNITS_PER_METRE, 2),
			"弹匣":String(TranslationServer.translate("%d 发 · 装填 %d 秒")) % [Turret.CAPACITY[i], Turret.RELOAD[i]],
			"红 / 黑 / 蓝":"%d%%  /  %d%%  /  %d%%" % [limits.x,limits.y-limits.x,100-limits.y]}
	entries.append(turret)
	entries.append({"title":"铁男","group":"重型守卫","keywords":"首领 抓捕 冲锋 机械臂 锚钩 协战 破门",
		"icon":Iron.IronArt.icon(),"model":"res://pixel_top/models/patrol-iron.tscn",
		"facts":{"生命":str(Iron.MAX_HP),"阶段转换":String(TranslationServer.translate("%d / %d 生命")) % [Iron.MAX_HP*2/3,Iron.MAX_HP/3],
			"脱战恢复":String(TranslationServer.translate("休整 %d 秒后，每秒 +%d")) % [Iron.RECOVERY_DELAY,Iron.RECOVERY_PER_SECOND],"地面掉落":"万能钥匙 · 稀有录像带"},
		"sections":{
			"唤醒条件":"铁男在主走廊待机。满警戒时离开旧工具间、击毁 5 台巡卫或取得基地大门钥匙卡，均可唤醒他。每局仅唤醒一次。",
			"击败奖励":iron_reward() + String(TranslationServer.translate("大门钥匙卡若还在监控室的普通保险柜内，也会随铁男掉落。")),
			"阶段变化":"进入第二阶段后，铁男会预判走位、重砸地面并发射锚钩。用刀切断钢索或闪现脱身。第三阶段出招更快，回血不会重置阶段。",
			"反击时机":String(TranslationServer.translate("铁男冲锋撞墙后眩晕 %d 秒。积热满时停机 5 秒，受到的伤害提高 50%%。被抓时可挣扎或用法术击破捕获臂。")) % Iron.WALL_STUN,
			"远程反制":String(TranslationServer.translate("铁男受到远程攻击后举盾 %d 秒，挡下正面 120° 内的飞行物。护盾每 %d 秒恢复。铁男进不了小道。")) % [Iron.SHIELD_DURATION, Iron.SHIELD_COOLDOWN],
			"部署炮台":String(TranslationServer.translate("铁男举盾反击时，花 %d 秒部署炮台，收招 %.2f 秒。飞踢可打断部署，护盾仍然生效。炮台生命 %d，等级随警戒变化。最多保留 %d 座，新炮台替换最早的一座。铁男被击败时，部署的炮台全部自毁。")) % [Iron.DEPLOY_WINDUP, Iron.DEPLOY_RECOVERY, Turret.IRON_HEALTH, Turret.IRON_LIMIT],
			"附近巡卫":"交战时，5 米内最多有 1 台巡卫协战，高警戒起为 2 台。直接击伤其他巡卫会引来反击，范围攻击不会。"}})
	return entries

static func _patrol(kind: int, elite: bool) -> Dictionary:
	var drone := kind == Patrol.Kind.DRONE
	var name := "无人机" if drone else "拘束盒"
	var base := Patrol.DRONE_HEALTH if drone else Patrol.BOX_HEALTH
	if elite: base = roundi(base * 1.5)
	var entry := {"title":("精英" if elite else "") + name,"group":"精英巡卫" if elite else "巡逻单位",
		"keywords":"俯冲突袭 牵引索 圆凳 桌底" if drone else "机械盒 牵引索 押送 圆凳 桌底",
		"icon":Patrol.portrait(kind),
		"model":"res://pixel_top/models/patrol-drone.glb" if drone else "res://pixel_top/models/patrol-box.glb",
		"facts":{"视野":"120° · 2.6 米" if drone else "150° · 2 米"},"bands":{},"sections":{}}
	entry.facts["脱战恢复"] = String(TranslationServer.translate("休整 %d 秒后，每秒 +%d")) % [Patrol.RECOVERY_DELAY, Patrol.PATROL_RECOVERY_PER_SECOND]
	if elite:
		entry.facts["密码卡"] = Vaults.ROOMS[kind]
		entry.sections["识别"] = String(TranslationServer.translate("警戒首次达到 40 时出现，头顶有金色菱形。移速提高 25%%，携带%s密码卡。维修后不补发密码卡。")) % TranslationServer.translate(Vaults.ROOMS[kind])
	for i in BANDS.size():
		var points: int = BANDS[i]
		var tier := Alert.tier_for(points)
		entry.bands[points] = {"生命":str(roundi(base*(1.0+0.25*tier))),
			"俯冲冷却" if drone else "牵引冷却":String(TranslationServer.translate("%s 秒")) % str((12.0 if drone else 18.0)*Move.RATE[tier]) if tier else "未启用",
			"首次维修":String(TranslationServer.translate("%d 秒")) % Security.repair_seconds(kind,i,0)}
	if drone:
		entry.sections["攻击"] = String(TranslationServer.translate("每 %s 秒出手一次。体力至少剩一半时，撞击消耗 %d 点体力。低于一半时优先追加拘束具。")) % [str(Patrol.DRONE_INTERVAL*(0.75 if elite else 1.0)), Patrol.DRONE_HIT_DAMAGE]
		entry.sections["催眠脉冲"] = "近战未被闪避时，有 15% 的概率改用催眠脉冲。普通无人机的加值为 10，精英为 20。每点智力提供 8% 抵抗概率。"
		entry.sections["俯冲突袭"] = "俯冲命中消耗 12 点体力。向红线两侧躲开，撞墙后无人机会停机 0.75 秒，趁机反击。"
		entry.sections["圆凳堵路"] = "无人机会瞄准 0.6 秒，再发射牵引索，射程 2 米。与俯冲共用冷却。警戒不足 20 时也能牵引，冷却 12 秒。"
		entry.sections["桌底"] = "仰躺藏进桌底，能避开中空和高空无人机的视线。"
	else:
		entry.sections["攻击"] = String(TranslationServer.translate("攻击距离 0.5 米，连续命中时平均每秒消耗 %.1f 点体力。拉开距离可躲开。击伤正在押送的拘束盒可以打断押送。")) % Patrol.BOX_DAMAGE_PER_SECOND
		entry.sections["牵引索"] = "波动拳能拦住钩头。被拉住时仍可攻击和施法，闪现或击晕拘束盒可以脱身。"
		entry.sections["追击"] = "拘束盒会挪开挡路的圆凳，也能发现桌底的你，靠近桌沿后伸入夹臂。"
	entry.sections["就地处置"] = String(TranslationServer.translate("先收紧牵扯型装备，给震动装备和电击项圈充满电并重新开启。")) + (String(TranslationServer.translate("再根据你的动作限制相应部位。追加装备会消耗库存。")) if drone else String(TranslationServer.translate("随后优先没收一件随身或附近的道具，再检查拘束具的锁和松紧。不会搜查空间背包。")))
	entry.sections["遥控"] = "巡卫有时会调高震动装备的档位，代替本次攻击。"
	entry.sections["停机掉落"] = String(TranslationServer.translate("每次掉落%s和随身物品。每轮首次停机另掉 1 把钥匙，普通拘束具钥匙占 80%%，万能钥匙占 20%%。")) % TranslationServer.translate("尖锐的铁片" if drone else "锋利的铁片")
	entry.sections["维修"] = String(TranslationServer.translate("同一台每次重启后，下次维修多花 %d 分钟。收押后重置维修次数和钥匙掉落次数。")) % (Security.REPEAT_REPAIR_SECONDS/60)
	return entry

static func traps() -> Array:
	var floor_plate := {"title":"地板压板","group":"地板陷阱","keywords":"感知术 跳跃 排雷","icon":_icon(0),
		"facts":{"判定":"布置时选定催眠地板，其余踩中时抽取效果"},"bands":{},
		"sections":{"识别":"感知术用粉色螺旋标出催眠地板，用金色叹号标出其他压板。站立跳跃时可以越过，落地仍会触发。",
			"触发概率":"30% 的压板是催眠地板。其余压板通常有 6 种效果，各占 1/6。佩戴震动装备时加入震动陷阱，7 种效果各占 1/7。",
			"重置":"警戒升档会补放压板，降档时保留原布局。带叉号的压板已失效。收押后重新布置。",
			"替身探路":"「替身术增强」达到 3 级后，可以控制替身触发压板、绊线和红外线。替身随即消失，警报和封门照常生效。"}}
	var entries := [floor_plate]
	for tier in FloorTraps.COUNT.size():
		floor_plate.bands[BANDS[tier]] = {"基础数量":String(TranslationServer.translate("%d 块")) % FloorTraps.COUNT[tier]}
	var descriptions := {
		Kind.BIND:[Gear.texture(Gear.Mark.CUFFS),"四肢 手腕 镣铐","优先补齐四肢空位，再重新施加已有拘束具。整套上身绳缚或双手包裹各算一次。"],
		Kind.STIMULUS:[Gear.texture(Gear.Mark.HEART),"快感装备 乳环 贞操带","从可穿戴的装备中抽取，普通乳环也可能升级。最后会戴上贞操带并上锁，已有的会补锁。贞操带不计入追加上限。"],
		Kind.MARK:[Strip.status_icon(Strip.Id.MARK),"持续状态","快感获取量提高 50%。重复触发时保留较长的剩余时间，倍率不叠加。"],
		Kind.ALARM:[preload("res://factory/art/alert_dial.svg"),"增援 无人机","发出大声警报，先增加警戒再呼叫无人机。增援满员时，附近空闲无人机会赶来调查。"],
		Kind.HEELS:[Gear.texture(Gear.Mark.SHOE),"鞋履 脚掌 脚趾","换上带锁高跟鞋，保留脚踝装备。跳跃距离减半，换姿势更慢。"],
		Kind.HEAD:[Gear.texture(Gear.Mark.MASK),"口球 眼罩","口球和眼罩分别上锁。已有同级或更强的装备只补锁，保留耐久。"],
		Kind.HYPNOSIS:[preload("res://mods/hypnosis/spiral.svg"),"催眠 暗示 智力","每点智力提供 8% 抵抗概率。未抵抗时，可能增加 30 点催眠值、施加暗示或增加快感。催眠成功时角色周围会出现粉色波纹。"],
		Kind.VIBRATION:[Strip.status_icon(Strip.Id.OVERDRIVE),"震动装备 强制高档 充电","充满所有震动装备的电量并强制高档运行。期间不耗电，无法遥控。重复触发只保留较长的剩余时间。"]}
	for kind in Kind.values():
		var data: Array = descriptions[kind]
		var entry := {"title":FloorTraps.NAMES[kind],"group":"地板压板","icon":data[0],"keywords":data[1],
			"facts":{"触发概率":"占全部压板的 30%" if kind==Kind.HYPNOSIS else ("普通压板 · 佩戴震动装备时 1/7" if kind==Kind.VIBRATION else "普通压板 · 通常 1/6 · 佩戴震动装备时 1/7")},
			"bands":{},"sections":{"效果":data[2],"避开压板":"施放感知术找出压板，绕行或跳过。落点也要避开压板。"}}
		for tier in Alert.TRAPS.size():
			var rules: Dictionary = Alert.TRAPS[tier]
			var facts := {}
			match kind:
				Kind.BIND: facts["施加上限"] = String(TranslationServer.translate("%d 次")) % rules.bindings
				Kind.STIMULUS: facts["追加上限"] = String(TranslationServer.translate("%d 件")) % rules.devices
				Kind.MARK: facts["持续时间"] = String(TranslationServer.translate("%d 分钟")) % (rules.mark/60)
				Kind.ALARM: facts["警戒变化"] = "+%d" % rules.alarm
				Kind.HEELS: facts["装备等级"] = String(TranslationServer.translate("%d 级")) % maxi(2,tier+1)
				Kind.HEAD:
					facts["口球"] = "马具口球" if tier >= 2 else "普通口球"
					facts["眼罩"] = String(TranslationServer.translate("%d 级")) % maxi(2,tier+1)
				Kind.VIBRATION: facts["持续时间"] = String(TranslationServer.translate("%d 秒")) % rules.overdrive
			entry.bands[BANDS[tier]] = facts
		entries.append(entry)
	entries.append_array(_devices())
	return entries

static func _rule_sentence(key: String) -> String:
	var stop := String(TranslationServer.translate("。"))
	return Terms.description(key).trim_suffix(stop) + stop

static func _devices() -> Array:
	var wire := {"title":"绊线","group":"通道陷阱","keywords":"拌线 跌倒","icon":_icon(1),
		"facts":{"触发":"摔倒并追加腿部拘束"},"bands":{},
		"sections":{"通过":"跳过绊线，或坐下、躺下挪过去。隐身时仍会触发。优先绑住脚踝，再绑小腿和大腿。",
			"拆除":"空出一只手，在任一端选择「解开」。也能用小刀或铁片切断线身，或用魔法弹击毁一端。"}}
	var laser := {"title":"红外线","group":"通道陷阱","keywords":"激光 光束 封门 探头","icon":_icon(2),
		"facts":{"报警后停用":String(TranslationServer.translate("%d 秒")) % Lines.RESET},"bands":{},
		"sections":{"辨认高度":"看探头刻线。一道是低位，跳过。两道是中位，坐下或躺下。三道是高位，蹲下也能通过。",
			"通过与拆除":"闪红光时即将通电。趁断电或隐身时通过，也可以用魔法弹击毁任一端。",
			"报警":"附近巡卫赶来调查，周围普通门暂时上锁，可以提前开锁。"}}
	var arm := {"title":"捕获机械臂","group":"抓捕装置","keywords":"机械爪 捕获臂 夹爪 挣扎","icon":_icon(3),
		"facts":{},"bands":{},"sections":{"躲避":"感知术能标出机械臂。红圈停止跟踪后离开圈内，跳过夹爪或躲到障碍物后。",
			"脱身":"黄圈走完时追加一件装备。挣扎时让滑块留在目标区，或用魔法弹击破机械臂。瞬移也能脱身。",
			"破坏":"橙条表示剩余耐久。机械臂损毁后，本局不再启动。"}}
	var gate := {"title":"安检门","group":"门禁装置","keywords":"检查 门禁 安检报警","icon":_icon(4),
		"model":"res://pixel_top/models/alarm-gate.tscn","facts":{"位置":"监控室 · 档案室"},"bands":{},
		"sections":{"通行":"进出都要满足门上的全部要求。空间背包内物品免检。要求出示门卡时，先把卡取到随身栏。",
			"报警":String(TranslationServer.translate("隐身或任一项未通过都会报警。附近 6 米内的巡卫会赶来。安检暂停 %d 秒，门禁仍然有效。")) % Gate.COOLDOWN,
			"收押后":"重新抽取检查条件。"}}
	for i in 3:
		var band: int = [0,40,70][i]
		wire.bands[band] = {"追加上限":String(TranslationServer.translate("%d 件")) % (i+1),"首件":"优先上锁" if i==2 else "视装备而定"}
		laser.bands[band] = {"通电 / 断电":String(TranslationServer.translate("%d 秒 / %d 秒")) % [3+i,Lines.PERIOD-3-i],
			"警戒变化":"+%d" % Gate.ALARM_POINTS[i],"封门":String(TranslationServer.translate("%d 秒")) % (10+5*i)}
		var security: int = [0,40,90][i]
		arm.bands[security] = {"耐久":str(Arm.HP[i]),"瞄准":String(TranslationServer.translate("%s 秒")) % str(Arm.AIM[i]),"追加间隔":String(TranslationServer.translate("%d 秒")) % Arm.INTERVAL[i]}
		gate.bands[security] = {"检查条件":String(TranslationServer.translate("%d 项")) % (i+1),"警戒变化":"+%d" % Gate.ALARM_POINTS[i]}
	var chest := {"title":Terms.RULES.chest[1],"group":"可选机关","keywords":"补给箱 开箱 拘束","icon":_icon(5),
		"facts":{"启用条件":"开局选择「箱盖机关」","追加数量":"1 件"},
		"sections":{"触发":_rule_sentence("chest"),"开箱":"触发后，依次检查脚踝、手腕、脚掌和脚趾，在首个可用部位追加一件拘束具。没有可用部位时，箱盖会发出较大响声。",
			"安全容器":"旧工具间内的容器、保险箱、密码箱和装有门钥匙的容器不会触发。"}}
	var modifiers := {"title":Terms.GROUPS[6],"group":"可选规则","keywords":"开局 词条 危险值","icon":_icon(0),
		"facts":{"启用条件":"开局选择对应词条"},"sections":{}}
	for key in Terms.RULES:
		var rule: Array = Terms.RULES[key]
		if rule[0] == 6: modifiers.sections[rule[1]] = _rule_sentence(key)
	return [wire,laser,arm,gate,chest,modifiers]
