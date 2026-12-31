# 拘束具数据

查询经 `player/restraint_traits.gd`：`Traits.row(kind)` 取一行，`Traits.of(kind, name)` 取谓词等级；其他脚本经 `Binding.Traits` 调用。手里有实物时用 `item.trait_of(name)`，它把当前状态算进去。名称一律写字面量，静态检查靠它找调用者。
返回值是整数；要布尔值的地方写 `> 0`。整套穿戴算出来的效果问身体：`body.trait_of(name)`，见「全身谓词」。

## 字段

以 `player/restraint.gd` 的 `Kind` 枚举名为键，每种一块。数值写整数。没有缺省值，必写项漏写即报错。

| 字段 | 含义 | 必写 |
|---|---|---|
| `name` | 中文名。带分档前缀的种类只写基名，如「拘束皮带」 | 是 |
| `grade` | 默认品级，0 到 5 | 是 |
| `durability` | 耐久基数。K9 爪套按规格另取 `mods/k9/catalog.gd` | 是 |
| `durability_percent` | 耐久系数，80、90 或 100 | 是 |
| `family` | 材质，只写小写：`other`、`leather`、`cuff`、`collar`、`rope` | 是 |
| `traits` | `{谓词名: 等级}`，只写大于 0 的，没有就写 `{}` | 是 |
| `gear` | `items/` 下的感应装备 `.tres` 模板名 | 否 |
| `dildo_name` | 假阳具款名称。写了才有假阳具款 | 否 |

## 谓词

| 名称 | 含义 | 表里的等级 |
|---|---|---|
| `mouth_piece` | 口部件 | 1 |
| `head_harness` | 固定眼罩，主动滑脱效果减半 | 1 |
| `plug_socket` | 口栓本体，可安装内件 | 1 |
| `ball` | 口球 | 1 |
| `keeps_mouth` | 换装时保留的口部件 | 1 |
| `under_muzzle` | 受口套压制 | 1 |
| `deep_gag` | 顶到喉咙：闷气，念咒受更重限制 | 1 |
| `mouth_bound` | 少掉的口部念咒成功率，百分点 | 20、50、100 |
| `voice_strain` | 出声难忍，百分点 | 4、8、12、16、20、40 |
| `accessory` | 饰品：不算拘束件数 | 1 |
| `inserted` | 体内件 | 1 |
| `insert_pulse` | 内置设备的单档震动基础值（百分之一点） | 15、20 |
| `pulse_sensitivity` | 每点敏感的震动增幅（%） | 5、7 |
| `insert_pull` | 内置设备的单次牵扯基础值（百分之一点） | 12、20 |
| `pull_sensitivity` | 每点敏感的牵扯增幅（%） | 3、5 |
| `egg_slot` | 占跳蛋栏，要写明塞在哪 | 1 |
| `pull_out` | 靠拉出取下 | 1 |
| `pull_ring` | 通过拉环借力，脱钩后须回到钩旁重新对准 | 1 |
| `nipple_ring` | 乳环；2 能顶替 1 | 1、2 |
| `motor` | 有电机；2 是双倍容量 | 1、2 |
| `release_gain` | 取下时的快感 | 2、10 |
| `sleeve` | 单手套类；2 是加固 | 1、2 |
| `prayer_sleeve` | 背祷类 | 1 |
| `jacket` | 拘束衣部件 | 1 |
| `full_suit` | 全身衣 | 1 |
| `zipper` | 有拉链 | 1 |
| `tape` | 胶带 | 1 |
| `crotch` | 股间件 | 1 |
| `plain_tie` | 普通带绳；2 是宽的，能绑胸部 | 1、2 |
| `upgradable` | 能进阶、能染藏青 | 1 |
| `graded_name` | 名称前带普通／高级／强化 | 1 |
| `fixed_grade` | 不接受指定品级 | 1 |
| `key_only` | 只能开锁取下 | 1 |
| `metal` | 金属镣铐，过安检会响 | 1 |
| `weakens` | 减基础力量 | 1 |
| `hobbles` | 在脚踝也算小腿受限 | 1 |
| `lockable` | 能上锁 | 1 |
| `special_lock` | 锁上时是特殊锁：普通拘束具钥匙打不开，万能钥匙能开。正常操作没有途径锁上写了它的种类，游戏里还不会出现 | 1 |
| `self_locking` | 戴上即锁 | 1 |
| `hand_fastening` | 有徒手可解的扣 | 1 |
| `slip_track` | 能滑脱 | 1 |
| `stays_on` | 滑脱上限归零仍不掉 | 1 |
| `no_struggle` | 不能挣扎 | 1 |
| `abrades` | 能磨损 | 1 |
| `catch_edge` | 有能勾住的边 | 1 |
| `any_material` | 不挑主材质 | 1 |
| `k9` | K9 件 | 1 |
| `k9_paw` | K9 爪套 | 1 |
| `escape_worth` | 逃出奖励权重，百分点；没写就不计 | 50、100、125、200、250、400 |

没写的谓词等级是 0。名字登记在 `player/restraint_traits.gd` 的 `NAMES`，新增谓词要同批写进上表。`of()` 遇到没登记的名字会报错，不当 0 用。

### 随状态变的名称

只有下面五个，其余 `item.trait_of()` 等于表值。

- slip_track：胸绳和带上臂束带的实物为 0。
- catch_edge：上着锁时至少为 1。
- deep_gag：假阳具款为 1；塞芯掉了为 0。
- mouth_bound：深款有任一轨松脱为 75，否则 100；Ⅱ型恒为表值 100。
- voice_strain：深款至少 30，其中马具口球 40。口套未松脱另加的 8 点算在全身的 `voice_strain` 里。

写了 `lockable` 的种类要真能存住锁。绳索、手部胶带、饰品、白布口塞、布团、X 形胶带堵嘴、口栓内件和Ⅱ型全身衣不写 `lockable`，其余种类都要写。

## 全身谓词

`body.trait_of(name)` 问整套穿戴的效果，`item.trait_of(name)` 问手里这一件。返回不小于 0 的整数，名字没登记就报错。问全身时接收者写 `body`，静态检查靠它分清两张表。名称登记在 `player/restraint_traits.gd` 的 `BODY_NAMES`。变身期间全部是 0。

| 名称 | 含义 | 等级 | 怎么来 |
|---|---|---|---|
| `arm_bound` | 手臂受限 | 0–3 | 大臂 1，小臂 2；手被绑 2，再加小臂 3 |
| `leg_bound` | 腿部受限 | 0–3 | 大腿 1，小腿或踝部 `hobbles` 2；脚被绑且大腿、小腿都受限 3 |
| `hands_bound` | 手被绑 | 1／0 | 手部件、全身衣、拘束衣的大臂带，以及占 `armbinder` 槽的（单手套、前爪套、拘束衣腕件） |
| `feet_bound` | 脚被绑 | 1／0 | 并踝，或脚掌、脚趾有拘束具 |
| `ankles_together` | 并踝 | 1／0 | 踝部件与全身衣；短链脚镣、未勒紧的皮革踝铐不算 |
| `blinded` | 视线受阻 | 0–5 | 眼罩品级 |
| `mouth_bound` | 口部受限：少掉的口部念咒成功率 | 0–100 | 占嘴那一件的 `mouth_bound`；大于 0 即嘴被占 |
| `voice_strain` | 出声难忍 | 0–48 | 占嘴那一件的 `voice_strain`；马具口球外有未松脱口套另加 8 |
| `breathless` | 呼吸不畅 | 1／0 | 深款、布团、Ⅱ型、未松脱的口套，不叠加 |
| `neck_pressure` | 颈部压迫 | 0／10／25 | 项圈贴身 10、紧勒 25 |

`mouth_bound`、`voice_strain`、`breathless`、`neck_pressure` 现问现算；其余在整套重算时存下。

这些不是谓词，直接读身体：件数与容量 `restraint_count`、`worn_restraints`、`leg_pieces`、`impairment_sources`、`forefoot_binding_count`、`hand_capacity`、`palm_finger_count`；只分大臂、小臂的 `arm_impairment`（立绘和状态图标用）；要知道占嘴的是哪一件时用 `effective_gag()`；`sealed_suit`、`wearing_heels`、`upper_back_method`。

## 判断种类

产品代码不写种类名单，一律问谓词。`tools/verify_restraints.gd` 判红：数组、字典或 `match` 分支里列多种种类；同一对象连比多种（三元与 `elif` 也算）；相邻分支各比一种而做的事相同（字符串也算）；拿查表当名单；经别名、变量或按名字写的种类；材质数组，除非同句有 `primary` 且正好是皮革与绳索。判不出：整数代替枚举名（产品里其它整数种类与之同形）。
它还要求每个谓词有调用者、问到的名称都登记过。

槽位发哪一种、图标模型声音文字按种类取值，用查表常量。查表按“文件＋常量名”登记在 `verify_restraints.gd` 的 `TABLES`，槽位表以外只许取值。

### 什么时候加谓词

- 两种以上拘束具因为同一个性质走同一段逻辑，就加谓词；含义写性质本身。
- 只有一种拘束具独有的行为，直接写 `kind == Kind.X`。
- 问的是材质就读 `family`。“挣不动、切不断”是金属材质的性质，问 `Family.CUFF`。
- 两个谓词眼下种类相同、含义不同时各立各的。

加谓词要同批做：`restraint_traits.gd` 的 `NAMES`、`restraints.json` 各行、上面的谓词表；随状态变的在 `restraint.gd` 的 `trait_of()` 加分支。

### 单种规则

| 种类 | 独有什么 |
|---|---|
| 肛钩 | 要有挂点（项圈或腕绳）才能戴；挂点受损时带来快感；一次取出 |
| 拉珠 | 按颗数拉出，名称带尺寸 |
| 木枷 | 只在脚踝；不能与全身衣同戴 |
| 贞操带 | 一件占两个部位；开锁后徒手解开 |
| 腿环 | 戴在腿根，收纳不磨损它；不计逃出奖励 |
| 手铐 | 腕部唯一能与腕绳并存的 |
| 皮革踝铐 | 勒紧超过 100% 才并踝 |
| 短链脚镣 | 戴着不并踝；其它踝部件都并踝，皮革踝铐例外 |
| 马具口球 | 口套的底座；能固定眼罩 |
| 马具口衔、马具开口器、马具口栓 | 分别进入比原款高一级的随机池（2、4、4 级），固定眼罩，不能加装口套。马具口栓沿用口栓内件规则 |
| 口套 | 只能戴在马具口球外 |
| 口栓、内件 | 内件单独占栏，不单独计紧缚奖励，不享受环境加成。锁只固定口栓本体，不影响挣脱或勾出内件。内件脱落后口栓按普通口球算 |
| 布团 | 不顶喉咙但闷气 |
| 铃铛环 | 会响；拉力分档 |
| 震动乳环 | 唯一带电机的乳环 |
| 跳蛋 | 同时最多三枚，要指定塞在哪 |
| 震动棒 | 腿根有拘束具才能戴，随它取下；没有时先配腿环 |
| 贝贝啵（`INSERT_WAND`）、插入式震动棒（`CLASSIC_INSERT`） | 同一栏位，抽中后等概率选择。震动和牵扯分别计算敏感增幅，额外牵扯按档位折算 |
| 高跟鞋 | 上锁后不能滑脱；穿上时挤掉脚趾的拘束具 |
| 全身衣Ⅰ型 | 前后两条拉链各有一把锁 |
| 全身衣Ⅱ型 | 刺破才能挣扎；封住口部；不能上锁 |
| 拘束衣上衣、束带 | 分占前臂和上臂；同戴时互相减力 |
| 背祷单手套 | 可以套在普通单手套外，记住里面那件 |
| 背祷拘束袋 | 手臂背型不同；脱袋要用挂钩 |
| 加固束带 | 只有腕带能滑脱，且不看灵巧 |
| 肩带 | 随单手套走；不计逃出奖励 |
| 普通绳 | 在胸部变成胸绳，没有滑脱 |
| 上身绳缚 | 多段共用一套，前后绑法分开记 |
| 铃铛项圈、电击项圈 | 一个会响，一个带电量和电击 |
| K9 前爪、后爪、尾巴 | 前爪占手臂，后爪占腿根，尾巴占跳蛋栏；规格另存 |
| 分缠胶带、合缠胶带 | 一对分别缠手，一条把双手缠在一起 |

## 改在身拘束具

改完在身拘束具后的收尾只有 `player/body_parts.gd` 的 `settle_equipment()` 一处。穿脱、上锁、换款式时重算整套状态，耐久变化时刷新状态效果，双脚并拢状态改变时同步重算移动限制。下面这些公开方法自己会走到它，优先用它们：

| 要做的事 | 方法 |
|---|---|
| 穿、脱 | `equip_binding()`、`take_off()`、`remove_binding()`、穿一件现成实物用 `commit_binding()` |
| 上锁、开锁、调度挂锁 | `add_lock()`、`unlock()`、`padlock()` |
| 松紧 | `fit_site()`、`retighten_site()`、`retighten_one()`、`retighten_tension()`、`tighten_collar()` |
| 款式与绳缚背型 | `upgrade_site()`、`apply_belt_preset()`、`straighten_upper_rope()` |
| 开局整套穿戴 | `dress()` |

`install_binding()`、`erase_equipment()`、`erase_upper_rope()`、`set_assist_hook()` 只改不收尾，用完自己调一次 `settle_equipment()`。身体脚本之外不直接改在身实物的字段，没有合适的公开方法就在 `player/body_parts.gd` 加一个；身体脚本内部改完照样收尾，穿脱、锁、款式用 `settle_equipment()`，只动耐久一类用 `settle_equipment(false)`。后一种缓存值没变就只发 `durability_changed`，变了先发 `equipment_changed` 再发 `durability_changed`。挣扎、滑脱、钩子拖珠每帧走后一种：只有汇总状态变化时才需要整页重画。给还没穿上的新件、图鉴预览件和副本设字段不用收尾。

脱件通知若发在收尾之前，听众此时收紧别的件只会发 `durability_changed`，汇总留给外层收尾。

`_summary()` 只比较耐久变化会影响的缓存。新增这类状态时，在 `settle_equipment(false)` 对应的路径更新它，并用 `tools/verify_hud_refresh.gd` 对照整套重算结果和发出的信号。

变身的进出不改任何在身件，但会改变 `effective_binding_at()` 和汇总值：改了 `miracle_rank` 之后照样调 `settle_equipment()`。玩法读生效值用 `effective_binding_at()`，存档、穿脱和终幕读实物用 `binding_at()`。

批量穿戴只能压住信号（`dress()` 不可嵌套），不能推迟重算：抓捕与开局逐件挑选时要读前一件留下的绳缚、覆盖和受限状态，推迟会改变发到身上的装备。

产品脚本里，`player/body_parts.gd` 之外不得调身体的 `_` 方法、发 `equipment_changed` 或 `durability_changed`、对身体用 `set_block_signals`。`tools/verify_restraints.gd` 按名字判红这三条（汇总信号名只许跟 `connect`、`disconnect`），直接改在身实物的字段它判不出，拼接出来的名字、对别名的别名或函数返回的身体直接静音也判不出，要靠审查；`tools/verify_hud_refresh.gd` 核对各公开方法改完缓存已是最新、信号按改动性质发。

## 加一种拘束具

存档记 `Kind` 的数字，只能在末尾追加，发布后不得删改次序。

必做：

1. `player/restraint.gd`：`Kind` 末尾追加。
2. `player/restraints.json`：写一行。`traits` 按「谓词」一节逐个过一遍，腿环、肩带和口栓内件不写 `escape_worth`，其余种类都要写。
3. 模型：`factory/body_inspector.gd` 的 `ModelPaths` 加一项。素材连同 `.import` 一起提交。
4. 图标：`factory/gear_marks.gd` 的 `ByKind` 加一项。
5. 图鉴：`factory/guide_catalog.gd` 的 `BINDINGS` 加一项。
6. 穿法：默认种类改 `restraint.gd` 的 `kind_for()`；可选款改 `player/body_parts.gd` 的 `sample_kinds()`；镣铐改 `CUFFS_BY_SLOT`；口部件、乳环和单手套栏的可选款改 `CHOICES_BY_SLOT`，次序参与抽取，只在末尾追加。

逐项核对，按需改：

- `player/restraint.gd`：单种规则（`_init()`、`allows()`、`released_by()`），挂钩坐标 `FACE_PINS`。
- `player/body_parts.gd`：`allows_kind()` 的材质限制。
- `factory/portrait_panel.gd`：立绘按部位和种类分支。`factory/exhibit_view.gd`：模型展示。
- `factory/alert_rules.gd`：抓捕和陷阱给不给这一种。
- `factory/save_slots.gd`：`_can_restore()` 的部位和字段校验。
- `factory/run_state.gd`：`_binding_state()` 与读回处。这一种有自己的状态时，两头都要写，漏了读档就丢。
- `factory/event_log.gd`：`PUT_ON` 穿上用语、`NAME_HAS_SITE`（名字自带部位的件）。
- `factory/body_inspector.gd`：`TAKE_OFF_WORD`。`factory/exhibit_view.gd`：`FRONT_VIEW`。`factory/guide_catalog.gd`：`GUIDE_LEVELS`。
- `factory/binding_audio.gd`：`material_for()`，不写按材质取声音。
- `items/`：`gear` 指向的 `.tres`。
- 译文：发布前按 `AGENTS.md`「翻译维护」处理。
