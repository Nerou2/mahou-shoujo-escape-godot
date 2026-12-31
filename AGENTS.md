# 重制版界面约定

优先用控件、图标、刻线和状态变化传达玩法。界面已经表达的信息省去重复说明，文字留给必要的名称、操作和反馈。

状态和阈值优先用颜色搭配形状、位置或纹理表达。精确数值按需在悬停或键盘、手柄聚焦时显示。

## 房间规则

房间规则只写在 `factory/rooms.json`，代码经 `factory/rooms.gd` 查询，产品脚本不直接写房间名。改完用 Godot 无头运行 `--script res://tools/verify_rooms.gd`，退出码 0 为通过。

## 物品规则

工具、资料、通用物品、固定物品、箱内概率和星辉池名单只写在 `items/items.json`，某件工具或资料在哪些房间只写在 `factory/rooms.json` 的 `tools`、`papers`。代码经 `items/catalog.gd` 造物品和查名单，经 `items/draw.gd` 抽取，产品脚本不另写名单。录像带随 `player/skills.gd`，钥匙和门卡随房间与门，遥控器在 `items/remote.gd`，这几类不写行。模组或以后新增的录像带要在 `player/skills.gd` 登记；`items/catalog.gd` 只认登记过的录像带 id，存档里带未登记的 id 会被判「存档数据异常」。

加一件工具或资料：在 `items.json` 写一行，在收它的房间里列上 id（资料都要列进档案室的 `papers`），放好素材，素材连同 Godot 生成的 `.import` 一起提交，不改 `.gd`。id 用英文，存档记它，发布后不得改名。

- 工具：`{"name": "生锈的锯条", "kind": "tool", "rarity": 1, "weight": 1000, "base": "rusty_saw", "uses": 3, "effect": 0.05, "time": 1}`。`base` 是 `items/` 下的 `.tres` 模板名，决定用法；`icon`（相对 `items/`）、`model`（相对 `items/models/gear/`）、`note` 不写就用模板的。
- 资料：`{"name": "装箱单", "kind": "paper", "rarity": 1, "weight": 1000}`。图标随稀有度，模型缺省是 `items/models/gear/doc_<id>.glb`。
- `rarity` 是 1 普通、2 罕见、3 稀有。`weight` 是同一批候选里的相对权重，正整数。工具、资料和列进 `star_pool` 的物品必须写，没有缺省值，漏写即报错；其余物品不得写。同一批候选都写同一个值就是等概率。`weight` 影响四处抽取：箱内抽本房工具与资料、额外掉落的普通资料、「早有准备」赠送、星辉池同星级的物品。录像带和门卡没有权重。
- 要进星辉池，把 id 写进 `star_pool`，只收普通和罕见。同星级物品按 `weight` 抽；把它们的权重改得互不相等时，要同批改 `factory/archive_menu.gd` 星辉页「抽取规则」里的「同类奖品等概率抽取」那句。
- 房间里的清单次序参与抽取。每间房的 `tools` 要三档齐全，会出资料的房间 `papers` 也要三档齐全。
- 概率与 `share` 写万分比，且须是 100 的整数倍，因为抽取按整百分点。
- `chances.common_media` 是普通资料和录像带的额外掉落，每行 `[警戒, 资料, 录像带]`：后两项写万分比整数（按随机小数抽，不受整百限制），行与行之间按直线过渡。首行警戒为 0，警戒逐行递增，末行两个概率都是 0。
- 额外掉落的资料取本房 `papers` 里的普通资料，本房没有时取 `items.json` 里靠前的两种普通资料；两种取法都按 `weight` 抽，次序参与抽取。

通用物品的行为和存档写法在代码里：加一件要改 `factory/save_items.gd` 的存与读回；特殊行为的开关在 `items/catalog.gd`，新增存档标记的还要在 `factory/save_slots.gd` 加校验。

0.03 和 0.04 的旧局没有初始库存清单，首次读档按 `factory/old_saves.gd` 冻结的历史名单和概率还原，重新存档后保存清单。新内容只改当前配置。改动抽取逻辑后运行 `tools/verify_save_stock.gd`，核对旧档和修改权重后的读档。

改完用 Godot 无头运行 `--script res://tools/verify_items.gd`，退出码 0 且日志无 ERROR 为通过。

## 法术数据

每个法术自己的数据与说明只写在它自己的 `player/*_spell.tres`，说明里的数字写成 `{字段名}`；技能各级的说明在 `player/skills.gd`，随技能等级变化的法术提示在 `player/talent_build.gd` 的 `spell_hint()`，同时讲到几个法术的说明在 `factory/guide_catalog.gd` 与 `factory/guide_help.gd`；名册在 `player/talent_build.gd`。局内存档使用法术 `id`，发布后不得改名。天赋配置和预设文件沿用 0.04 路径格式。改完用 Godot 无头运行 `--script res://tools/verify_spells.gd`，退出码 0 且日志无 ERROR 为通过。

## 拘束具规则

拘束具的名称、品级、耐久、系数、材质、谓词和专用装备只写在 `player/restraints.json`，代码经 `player/restraint_traits.gd` 查询。表里写基名和默认品级，「普通」「高级」等前缀与进阶、藏青款的品级由 `player/restraint.gd` 决定。字段、谓词含义和加一种拘束具的步骤见 `docs/spec/restraints.md`。不得新写种类名单或是非属性，种类判断一律问谓词：手里有实物用 `item.trait_of("名称")`，只有种类号用 `Traits.of()`，名称写字面量。整套穿戴的效果（手臂、腿脚、视线、口部、呼吸、颈部）一律问 `body.trait_of("名称")`，不另存、不另算一份。`Kind` 只在末尾追加。改在身拘束具只经 `player/body_parts.gd` 的公开方法收尾，产品脚本里不在别处发 `equipment_changed`、`durability_changed`，走法见 `docs/spec/restraints.md`「改在身拘束具」。改完用 Godot 无头运行 `--script res://tools/verify_restraints.gd`，退出码 0 且日志无 ERROR 为通过；动了收尾或信号的另跑 `tools/verify_hud_refresh.gd`。

## 翻译维护

日常新增或修改内容时只维护中文原文。准备正式发布时，再按本次发布版本统一核对 `contrib/l10n/` 下的英日词表，补译新增文案、修订改动文案，检查占位符和界面显示。日常双版本打包不触发翻译更新。

## 双版本交付

版本号由用户指定。日常更新和打包保留现有版本名与内部版本号，不自动递增。

每次更新共用一份源码，运行 `pwsh -File ./build-both.ps1` 同步交付 `build/基地白盒.exe` 和 `build/发布版/逃出地下工厂.exe`。引擎路径可用 `-Godot` 指定。新增调试和作弊功能必须通过 `factory/build_mode.gd` 的 `allows_tools()` 限制，发布版不提供入口。两个版本分别使用自己的存档。

用户已授权在测试通过后正常关闭 `build/基地白盒.exe` 的试玩窗口，待进程退出再覆盖。交付前检查 `build/`，清理本次打包产生的临时副本。
