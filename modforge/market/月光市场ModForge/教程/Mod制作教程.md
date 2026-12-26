# Mod 制作教程（0.3.13 · ModForge）

本教程从「复制模板」开始，做出一个能安装、能开标签页、能读玩家状态、能保存设置、能控制拘束的插件。

---

## 0. 先搞清楚：Mod 能做什么、不能做什么

**能做**

- 在月光工坊面板顶部加自己的标签页和按钮。
- 读玩家：体力、魔力、速度、力量、灵巧、拘束、快感、位置等。
- 调游戏已有方法：穿/脱拘束、上锁、巡逻、警报、传送等。
- 存自己的设置到 `user://modforge/data/<id>/`。
- 通过市场分发 `.mfmod`，别人下载后热加载。

**不能做**

- 不能改游戏 exe/APK 本身；Mod 是运行时 GDScript。
- 不能保证跨版本兼容；`game` 字段只做展示，游戏更新后自行测试。
- 联机时只影响本机，房主/服务器判定优先。
- 不要加载不信任的 Mod；市场默认只建议本机/局域网。

---

## 1. 五分钟做第一个 Mod

### 1.1 复制模板

```bat
cd /d D:\ModForge
xcopy /E /I "02_源码\mods\_模板" "02_源码\mods\my_mod"
```

### 1.2 改 `mod.json`

```json
{
  "id": "my_mod",
  "name": "我的插件",
  "version": "0.1.0",
  "author": "你的名字",
  "description": "一句话说明这个插件做什么。",
  "game": "0.3.13",
  "api": 1,
  "entry": "main.gd",
  "tags": ["示例"]
}
```

规则：

- `id`：英文/数字/`_`/`-`，1–64 位，**全局唯一**；启用状态按 id 存。
- `version`：建议 `0.1.0`。
- `entry`：入口脚本，默认 `main.gd`。
- `api`：当前为 `1`。
- `mod.json` 必须在包的**根目录**，不能多套一层文件夹。

### 1.3 改 `main.gd`

模板已经写好生命周期，先只改这两处：

```gdscript
api.add_tab("我的插件", func(p): _build(p))
```

和 `_build()` 里的标题/说明。然后打包。

### 1.4 打包

```bat
node D:\ModForge\03_工具\make_mfmod.mjs ^
  D:\ModForge\02_源码\mods\my_mod ^
  D:\ModForge\市场\插件\my_mod.mfmod
```

输出一行：

```
[mfmod] my_mod v0.1.0 files=3 bytes=... -> ...my_mod.mfmod
```

把 `.mfmod` 放进 `市场\插件\`，双击 `市场\启动本地市场.bat`，脚本会先 `sync_market.mjs` 同步到本地市场，再启动服务器。

### 1.5 安装

**PC**

```bat
copy "市场\插件\my_mod.mfmod" "06_产物\PC\mods\"
```

重启游戏，打开「月光工坊」→「已安装 Mod」应看到 `my_mod`；顶部多出「我的插件」。

**Android / 本地市场**

1. 运行 `市场\启动本地市场.bat`（自动把 `插件\` 同步进本地市场）
2. 游戏内「模组市场」→ 刷新市场 → 安装 `my_mod`
3. 顶部多出「我的插件」，无需重启

也可以不开本地市场，直接在网页 `http://127.0.0.1:8899` 上传 `.mfmod`。

---

## 2. 目录结构

```
my_mod/
├─ mod.json          # 清单
├─ main.gd           # 入口，extends Node
├─ assets/           # 可选，图片/数据；加载后解压到 user://modforge/cache/my_mod/
└─ README.md         # 可选
```

`make_mfmod.mjs` 会把整个文件夹打成 ZIP（store 模式），扩展名 `.mfmod`。

---

## 3. 生命周期

```gdscript
extends Node

var api

func mod_init(a) -> void:
    api = a
    # 只调用一次：保存 api、读设置、注册标签页
    api.add_tab("标题", func(page): _build(page))

func _build(page: VBoxContainer) -> void:
    # 玩家每次点这个标签页时调用；在里面 new 控件并 add_child
    pass

func _process(dt: float) -> void:
    # 可选；需要持续维持状态时用，别写重活
    pass
```

要点：

- 入口脚本必须 `extends Node`。
- `mod_init` 在节点加入场景后调用一次。
- `add_tab` 的第二个参数是 `Callable`，签名 `(page: VBoxContainer)`。
- 禁用/热重载时插件节点会被 `queue_free`，不要依赖静态状态。
- 不要在 `mod_init` 里假设玩家已经进游戏。

---

## 4. API 速查

`api` 是 `ModAPI`：

| 方法 | 返回 | 说明 |
|---|---|---|
| `log(msg)` | void | 写 `user://modforge.log`，同时进 logcat/控制台 |
| `notify(msg)` | void | 屏幕顶部提示 |
| `player()` | Node/null | 当前 `stage.player`；标题界面为 null |
| `body()` | Node/null | `player.body` 或 `online.body` |
| `online()` | Node/null | `online.gd` 自动加载节点 |
| `find_all(suffix)` | Array | 按脚本路径后缀找节点，如 `"factory/patrol.gd"` |
| `find_one(suffix)` | Node/null | 第一个 |
| `add_tab(title, builder)` | void | 加顶部标签页 |
| `cache_dir()` | String | `user://modforge/cache/<id>/` |
| `save_json(name, data)` | void | 写 `user://modforge/data/<id>/<name>.json` |
| `load_json(name)` | Variant | 读回；没有返回 null |

---

## 5. 常用写法

### 5.1 读玩家状态

```gdscript
var p = api.player()
if p == null:
    api.notify("先进入游戏")
    return
var stamina = p.get("stamina")
var limit = p.get("stamina_limit")
var speed = p.get("speed")
var worn = 0
var b = api.body()
if b != null:
    var w = b.get("_worn")
    if w is Dictionary:
        worn = w.size()
api.notify("体力 %s/%s 速度 %s 拘束 %d" % [stamina, limit, speed, worn])
```

标题界面 `player()` 为 null，必须判空；这是最常见的崩溃原因。

### 5.2 开关：加速

```gdscript
var speed_on := false

func _toggle_speed() -> void:
    var p = api.player()
    if p == null:
        api.notify("先进入游戏")
        return
    speed_on = not speed_on
    p.set("speed", 160.0 if speed_on else 64.0)
    api.notify("加速：" + ("开" if speed_on else "关"))
```

游戏某些状态会重置 `speed`，需要持续维持就加：

```gdscript
var tick := 0.0
func _process(dt: float) -> void:
    if not speed_on: return
    tick += dt
    if tick < 0.2: return
    tick = 0.0
    var p = api.player()
    if p != null: p.set("speed", 160.0)
```

### 5.3 保存/读取设置

```gdscript
var settings := {"speed_on": false}

func mod_init(a) -> void:
    api = a
    var saved = api.load_json("settings")
    if saved is Dictionary:
        settings = saved

func _save() -> void:
    api.save_json("settings", settings)
```

实际文件：`user://modforge/data/my_mod/settings.json`。

### 5.4 找游戏节点

```gdscript
var patrols = api.find_all("factory/patrol.gd")
for u in patrols:
    if u.has_method("show_contact"):
        u.call("show_contact", true)

var stage = api.find_one("pixel_top/stage.gd")
```

脚本路径以 `.gd` 结尾；`.gd.remap` 指向 `.gdc` 时仍以 `.gd` 结尾，PC/APK 通用。

### 5.5 穿/脱拘束

```gdscript
var b = api.body()
if b == null:
    return

# 眼罩：slot=&"eyes"，kind=3
# 参数：slot, kind, dildo_gag, false, advanced, navy, 耐久
b.call("equip_binding", &"eyes", 3, false, false, false, false, 0.8)

# 取下
b.call("unlock", &"eyes")
b.call("take_off", &"eyes")

# 上锁
b.call("add_lock", &"eyes")
```

常用 kind：

| kind | 名称 | kind | 名称 |
|---|---|---|---|
| 0 | 皮带 | 3 | 眼罩 |
| 2 | 口球 | 5 | 手铐 |
| 7 | 项圈 | 8 | 皮革踝铐 |
| 15 | 全身拘束衣 | 16 | 白布口塞 |
| 17 | 震动乳环 | 18 | 绳索 |
| 20 | 跳蛋 | 21 | 手指铐 |
| 24 | 上身绳缚 | 28 | 股绳 |

特殊：

- `kind=24` 用 `b.call("equip_upper_rope", front, back, grade, 0.8, false)`。
- `kind=20` 用 `b.call("equip_egg", &"anus_inner" 或 &"vagina_inner")`。
- `kind=29` 用 `b.call("wear_garter")`。

不同部位/外层有兼容规则，穿了全身衣/单手套时四肢会被覆盖；先脱外层。

---

## 6. 打包与安装命令

```bat
node D:\ModForge\03_工具\make_mfmod.mjs ^
  D:\ModForge\02_源码\mods\my_mod ^
  D:\ModForge\市场\插件\my_mod.mfmod
```

- PC 安装：复制到 `D:\ModForge\06_产物\PC\mods\`
- 安卓市场：网页上传 `.mfmod`，游戏内刷新安装
- 安卓手动：`user://modforge/mods/my_mod.mfmod`（需要文件管理器/root 或市场）
- 热重载：「已安装 Mod」→「重新扫描/热加载」

---

## 7. 调试

1. **游戏内日志**：`user://modforge.log`
   - PC（已迁到 D 盘）：`D:\ModForge\07_测试\PC用户数据\魔法少女又白给了 · 逃出地下工厂\modforge.log`
   - Android：`adb logcat | grep ModForge`
2. **面板自检**：「已安装 Mod」→「运行自检」；会打印 player/body/工坊 options/mod 数。
3. **加载失败**：看日志里的 `mod manifest missing` / `mod extract failed` / `mod entry missing` / `mod compile failed`。
4. **标签没出现**：`mod_init` 是否执行、`add_tab` 是否调用、builder 是否报错；禁用状态在 `user://modforge/enabled.json`。

---

## 8. 常见错误

| 现象 | 原因 | 处理 |
|---|---|---|
| `mod manifest missing` | zip 根目录没有 `mod.json` | 用 `make_mfmod` 打，不要把文件夹再套一层 |
| `mod entry missing` | `entry` 写错 | 默认 `main.gd`，注意大小写 |
| `mod compile failed` | GDScript 语法/缩进 | 同一文件统一用 tab 或空格；看 logcat 行号 |
| 标签不出现 | 没调 `add_tab`，或 builder 抛错 | 先 `api.log("init")`，再检查 `_build` |
| 点按钮崩溃 | 没判 `player()==null` | 标题界面先提示，不要直接 `p.get` |
| 换 id 后设置没了 | 数据目录按 id 分开 | 新 id 用新目录，属正常 |
| 安装后没加载 | 市场下载失败/被禁用 | 看「已安装 Mod」开关和日志 |
| 两个 Mod 抢同一标签名 | 标题可重复，但用户会混 | 用独特名字，如「XX 工具箱」 |

---

## 9. 发布前检查

- [ ] `mod.json` 的 id 唯一、版本号正确
- [ ] `main.gd` 在所有界面（标题/游戏内/房间）都不崩
- [ ] 所有 `player/body` 都判空
- [ ] 日志里没有 `SCRIPT ERROR`
- [ ] `.mfmod` 在 PC 和安卓各装一次
- [ ] 禁用 → 启用 → 热重载正常
- [ ] 说明里写清楚改了哪些游戏状态、是否只影响本机
- [ ] 不包含你不拥有版权的素材

---

## 10. 模板文件

- 模板目录：[02_源码/mods/_模板](D:/ModForge/02_源码/mods/_模板)
- 模板包：[市场/插件/mod_template.mfmod](D:/ModForge/市场/插件/mod_template.mfmod)
- 快速 API：[插件开发指南](插件开发指南.md)
- 市场部署：[使用说明](使用说明.md)