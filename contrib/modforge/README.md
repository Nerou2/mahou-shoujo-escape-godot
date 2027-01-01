# EscapeModBridge v1

编辑器和 Windows 白盒版可显式加载一个本地脚本。默认关闭，发布版忽略此参数。脚本与游戏拥有相同的文件、网络和进程权限，只加载你信任的代码。框架还可能自行扫描和加载其他插件。

在项目根目录用 PowerShell 运行示例。

```powershell
$entry = (Resolve-Path .\contrib\modforge\example.gd).Path
& '.\build\基地白盒.exe' -- "--modforge=$entry"
```

内置[月光工坊](../../mods/modforge/moonlight/README.md)可在标题页的「社区模组」中启用。显式传入 $entry 时优先加载指定入口。入口脚本须直接继承 Node，支持无参实例化。加载器读取脚本文本，资源依赖请使用本体已有的 res:// 路径或显式文件路径。框架自行处理 .mfmod 文件。

## 等待加速示例

在项目根目录运行 [wait_speed.gd](wait_speed.gd) 示例。

```powershell
$entry = (Resolve-Path .\contrib\modforge\wait_speed.gd).Path
& '.\build\基地白盒.exe' -- "--modforge=$entry"
```

进入房间后，按 `-` 或点击暂停键右侧的倍率按钮，在 2×、4×、8×、16×、32× 之间循环切换。按 `=` 或点击「等待」开始加速，期间可以换档。再次按 `=` 可恢复常速。点击「停止」、暂停游戏、切换场景或窗口失焦都会结束等待。

展开地图时，两个键仍用于缩放。普通游戏画面中，`-` 优先切换倍率。使用第 11 个法术栏时，请在键位设置中为它改绑其他键。

加速会影响整局模拟，包括敌人和物理运动。高倍率下单步时间较长，可能影响碰撞或操作时机。等待期间临时关闭镜头平滑跟随，防止高倍率下镜头偏离目标，停止时恢复原设置。

## 会话

入口节点的父节点就是接口。其他插件用 get_node_or_null("/root/EscapeModBridge") 查找。示例见 [example.gd](example.gd)。

- limits() 返回 api、max_level、max_credit、attribute_cap、skill_slots、extra_spell_slots、spell_slot_price、save_slots。
- session_changed(actor) 在脚本就绪后及切换场景时通知。菜单下 actor 为空。切场时释放旧角色引用。
- stage()、player()、body() 返回当局场景、角色和装备组件。局外返回 null。用这些方法替换按脚本名搜索节点的逻辑。
- stats() 返回 strength、dexterity、magic、mana、mana_limit、mana_stored、stamina、stamina_limit、pleasure，局外返回空字典。
- equipment_options(slot) 返回该部位的调试目录。调用 set_equipment(slot, option.kind, true, option.advanced, option.dildo_gag) 穿戴，调用 set_equipment(slot, kind, false) 移除。返回值表示目标状态是否达成。部位受覆盖等限制时可能失败。

## 技能和法术

catalog() 返回 skills、costs 和 spells。技能按 ID 查询，法术按资源路径查询，cost 是占用栏数。loadout() 返回当局技能等级、法术路径及容量，局外读取已保存配置。

profile() 读取独立的天赋草稿。用草稿的 choose_rank(id, rank)、set_skill(id, on)、adjust_slots(delta)、adjust_spell_slots(delta) 和接口的 set_spell(draft, path, on) 调整配置。检查返回值。玩家确认后调用 draft.save() 并检查是否成功。保存只影响后续开局。

旧版 _persist_unlock() 直接写配置，需单独迁移。不要写死 30000 经验或覆盖配置文件。技能选择保存为 ID 数组，等级单独记录。接口不自动改写旧版修改器的行为。

## 存档

save_info(slot) 只读，编号从 1 到 limits().save_slots。成功返回 room、time、seconds、debug 和 backup。越界返回空字典，空槽或读取失败返回带 error 的字典。读取经过本体校验和备份回退，建议打开列表时查询，避免每帧读盘。
