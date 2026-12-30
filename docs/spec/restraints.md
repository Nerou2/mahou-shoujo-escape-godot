# 拘束具数据

查询经 `player/restraint_traits.gd`：`Traits.row(kind)` 取一行，`Traits.of(kind, name)` 取谓词等级；其他脚本经 `Binding.Traits` 调用。手里有实物时用 `item.trait_of(name)`，它把当前状态算进去。
返回值是整数；要布尔值的地方写 `> 0`。名称一律写字面量。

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
| `ball` | 口球 | 1 |
| `keeps_mouth` | 换装时保留的口部件 | 1 |
| `under_muzzle` | 受口套压制 | 1 |
| `deep_gag` | 顶到喉咙：闷气，念咒受更重限制 | 1 |
| `mouth_bound` | 少掉的口部念咒成功率，百分点 | 20、50、100 |
| `voice_strain` | 出声难忍，百分点 | 4、8、12、16、20、40 |
| `accessory` | 饰品：不算拘束件数 | 1 |
| `inserted` | 体内件 | 1 |
| `egg_slot` | 占跳蛋栏，要写明塞在哪 | 1 |
| `pull_out` | 靠拉出取下 | 1 |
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
| `special_lock` | 锁上时是特殊锁：普通拘束具钥匙打不开，万能钥匙能开。目前没有途径锁上写了它的种类，游戏里还不会出现 | 1 |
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
- voice_strain：深款至少 30，马具口球 40。口套未松脱另加的 8 点在 `body_parts.gd` 的 `gag_pressure()`。

写了 `lockable` 的种类要真能存住锁：绳索、胶带、Ⅱ型全身衣与 K9 尾巴存不住，一律不写 `lockable`。

## 加一种拘束具

存档记 `Kind` 的数字，只能在末尾追加，发布后不得删改次序。

必做：

1. `player/restraint.gd`：`Kind` 末尾追加。
2. `player/restraints.json`：写一行。名称要带分档前缀的，把它列进 `restraint.gd` 的 `BELT_NAMES`、`ROPE_NAMES` 或 `ACCESSORY_NAMES`。
3. 模型：`factory/body_inspector.gd` 的 `ModelPaths` 加一项。素材连同 `.import` 一起提交。
4. 图标：`factory/gear_marks.gd` 的 `ByKind` 加一项。
5. 图鉴：`factory/guide_catalog.gd` 的 `BINDINGS` 加一项。
6. 穿法：默认种类改 `restraint.gd` 的 `kind_for()`；可选款改 `player/body_parts.gd` 的 `sample_kinds()`；镣铐改 `CUFFS_BY_SLOT`，口部件改 `MOUTH_KINDS`。

逐项核对，按需改：

- `player/restraint.gd`：`_init()`（练习品级、初始上锁、电机）、`allows()`、`released_by()`、`has_hand_fastening`、`has_slip_track` 等种类名单，挂钩坐标 `FACE_PINS`。
- `player/body_parts.gd`：`allows_kind()` 的材质限制。
- `factory/portrait_panel.gd`：立绘按部位和种类分支。`factory/exhibit_view.gd`：模型展示。
- `factory/alert_rules.gd`：抓捕和陷阱给不给这一种。
- `factory/save_slots.gd`：`_can_restore()` 的部位和字段校验。
- `factory/run_state.gd`：`_binding_state()` 与读回处。这一种有自己的状态时，两头都要写，漏了读档就丢。
- `factory/event_log.gd`：穿上、脱下的提示用语。
- `factory/binding_audio.gd`：`material_for()`，不写按材质取声音。
- `items/`：`gear` 指向的 `.tres`。
- 译文：发布前按 `AGENTS.md`「翻译维护」处理。
