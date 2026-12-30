# 拘束具数据

查询经 `player/restraint_traits.gd`：`Traits.row(kind)` 取一行，`Traits.of(kind, name)` 取谓词等级；其他脚本经 `Binding.Traits` 调用。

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

| 名称 | 含义 |
|---|---|
| `lockable` | 能上锁 |
| `special_lock` | 锁上时是特殊锁：普通拘束具钥匙打不开，万能钥匙能开 |

没写的谓词等级是 0。名字登记在 `player/restraint_traits.gd` 的 `NAMES`，新增谓词要同批写进上表。`of()` 遇到没登记的名字会报错，不当 0 用。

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
