# 月光工坊 · ModForge（0.3.18 扩展）

> 本目录是主项目的可选 Mod 扩展与本地市场源码，不参与主游戏构建；不包含游戏素材。

《魔法少女又白给了 · 逃出地下工厂》**0.3.18 联机版**的 Mod 合集与本地市场源码。

- **11 个独立扩展**：每个都是标准 `.mfmod`，可单独启用/禁用。
- **源码完整**：`mods_src/<id>/` 一个 Mod 一个目录，含 `mod.json` + `main.gd`。
- **本地市场**：Node.js 零依赖服务器 + 网页上传 + 游戏内刷新/安装。
- **PC 面板**：左侧分组导航；**安卓**：顶部标签；两端共用同一套 Mod API。
- 仓库**不包含游戏本体、游戏素材、APK/EXE**，避免版权与体积问题。

## 目录

```
.
├─ mods/                 # 11 个成品 .mfmod（可直接放进游戏 mods/ 或市场插件/）
├─ mods_src/             # 每个 Mod 的源码，一目录一个
│  ├─ advanced_traits/
│  │  ├─ mod.json
│  │  └─ main.gd
│  └─ ...
├─ docs/                 # 使用教程、扩展说明、Mod 制作教程、技术说明
├─ market/               # 本地市场源码（不含 node.exe 与生成的 server/data）
├─ src/core18/           # 0.3.18 ModForge 核心（单文件 GDScript）
└─ tools/make_mfmod.mjs  # 把源码目录打包成 .mfmod
```

## 11 个扩展

| ID | 名称 | 作用 |
|---|---|---|
| `advanced_traits` | 高级特质 | 21 技能 3 级、8 法术、5 处敏感、额外点数，可逐项勾选 |
| `carry_in` | 携带道具 | 用原版野外补给生成绳/皮革/口球/玩具/白布；背包满时放脚下或箱子 |
| `challenge_plus` | 挑战模式 | 警戒钉在 20/40/70，可选巡逻加速，记录挑战时长 |
| `cursed_collars` | 诅咒项圈 | 金属/皮革/高级皮革/绳/乳胶 5 种，敌人发现后按行动逐件生长、上锁 |
| `parole_mode` | 假释模式 | 敌人不抓你；被发现后用原版 `Wardrobe.restore` 恢复整套 32 件并上锁 |
| `pet_mode` | 宠物模式 | 敌人发现后启动；强制趴地、玩具锁满；站起补绳索+眼罩+口球 |
| `sensitivity_plus` | 敏感特质 | 开局 5 处敏感满级，可补天赋点 |
| `sensory_training` | 感官训练 | 堵嘴 + 黑暗训练，锁马具口球/皮革眼罩，显示训练时长 |
| `telekinesis` | 念动力 | 远程抓最近地面物品；自动补原版 telekinesis 控制器 |
| `trap_plus` | 更多陷阱 | 原版地板陷阱额外布置；立即 +8 或每 60 秒补 |
| `minimap` | 小地图 | 可拖动；画房间地形、队友绿点、巡逻橙点；点击地图/坐标/最近队友传送 |

详细规则与已知限制见 [`docs/扩展Mod说明.md`](docs/扩展Mod说明.md)。

## 打包一个 Mod

```bash
node tools/make_mfmod.mjs mods_src/minimap mods/minimap.mfmod
```

`.mfmod` 是 ZIP（store）格式：根目录 `mod.json` + 入口 `main.gd`。
`mods/` 里的成品和 `mods_src/` 源码应当保持同步。

## 安装到游戏

### PC

把 `.mfmod` 放进游戏目录的 `mods/`，启动游戏后按 **F10** 打开面板，在「已安装 Mod」确认启用。
也可以运行本地市场，在游戏内「模组市场」→「刷新市场」→「安装」。

### 安卓

用本地市场安装：电脑启动 `market/月光市场ModForge/启动本地市场.bat`，
游戏内市场地址填服务器打印的局域网 IP（雷电常见 `http://192.168.2.7:8899`）。
内置扩展版 APK/EXE 不在本仓库，见 Releases。

## 本地市场

`market/月光市场ModForge/` 是源码；完整可分发包（含 `runtime/node.exe`）放在 Releases。
仓库内启动方式：

```bat
cd market\月光市场ModForge
启动本地市场.bat
```

启动脚本会依次查找：
1. `runtime\node.exe`
2. 根目录 `node.exe`
3. PATH 里的 `node.exe`
4. 常见安装目录（Program Files / LocalAppData / chocolatey / scoop / C:\nodejs / D:\nodejs）
5. 注册表 `HKLM/HKCU\SOFTWARE\Node.js`

找不到 Node 时会弹窗并打开 Node.js 下载页。服务器已在 8899 运行时不会重复启动，直接开网页。

## 兼容性

- 游戏：**0.3.18 联机版**（PC / Android）。
- Mod API：`1`。
- 核心源码：`src/core18/modforge18.gd`，单文件 GDScript，可注入 `online.gd`。
- 0.3.18 使用 `.gdc` 脚本 + `sparsepck`，Mod 通过运行时 `GDScript.new().source_code` 加载，不修改游戏文件。

## 文档

- [使用教程](docs/使用教程.md)
- [扩展 Mod 说明](docs/扩展Mod说明.md)
- [Mod 制作教程](docs/Mod制作教程.md)
- [技术说明](docs/技术说明.md)
- [游戏教程](docs/游戏教程.md)

## 版权与边界

- 本仓库只包含 Mod 框架、扩展源码和市场源码，**不包含游戏本体、游戏素材或修改后的 APK/EXE**。
- 游戏本体与素材版权归原作者；请在自己拥有的游戏副本上使用。
- 联机修改只影响本机，房主/服务器判定优先。
- 市场默认无鉴权，只建议开在可信局域网。
- 本目录代码作为上游项目的贡献，按 **GPL-3.0-only** 提供，见仓库根目录 `../LICENSE`；游戏素材版权归原作者，不随本目录分发。

## 构建产物

APK、PC EXE、含 Node 的市场完整包体积较大，不随本目录提交；需要时在本地构建或通过 Release 附件分发。
