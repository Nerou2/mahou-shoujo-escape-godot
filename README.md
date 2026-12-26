# 魔法少女又白给了 · 逃出地下工厂

0.03-fix4 新增三档场景光影，更新战斗特效和音效。「早有准备」改为开局掉落物品，各级效果累加。编辑器与 Windows 白盒版可接入 [ModForge 开发接口](contrib/modforge/README.md)。正式版关闭外部脚本加载。

Godot 版游戏工程。使用 Godot 4.7.2 打开 `project.godot`，按 F5 运行。

[下载 Windows 正式版和 Android 安装包](https://github.com/Nerou2/mahou-shoujo-escape-godot/releases)

0.03-fix4 沿用 0.03、0.03fix、0.03fix2 和 0.03-fix3 的成长、天赋和局内存档。只玩过 0.03 存档修订版时沿用该版进度。新玩家从 1 级、12 点天赋开始。

点击标题页的档案名可切换个人档和预设档。预设档从 18 级开始，经验、天赋、录像带、魔法币、仓库和撤离记录独立保存。重启游戏默认进入个人档。

个人档和预设档共用 24 个手动存档位。读取局内存档时，后续收益归入开局时使用的档案。

Windows 正式版默认沿用用户目录。需要便携存档时，将存档文件复制到游戏同级的 `Saves` 文件夹。两处都有存档时优先读取可写的便携存档，空文件夹不会遮住旧进度。用户目录无法写入时，游戏会尝试复制存档到 `Saves`，保留原文件。

## 郊狼配对

在标题页或暂停菜单点「郊狼」，阅读并确认提示，用 DG-LAB 4 在 90 秒内扫码。本版支持郊狼 3.0 和负鼠 1.0 的独立设置，已移除旧版 V3 协议。

- **受击模式**随敌人攻击和陷阱触发。
- **共感模式**可跟随指定装备或当前震动最强的装备。

设备和通道均需启用。游戏按已上报的最低上限限制输出。连接未确认、上限未知、通道静音或过热时，测试及自动输出均停用。暂停游戏、返回标题、断开配对或点击「停止输出」后，需要手动重新启用。游戏只保存配置，重启后需重新配对。

## 许可

Copyright (c) 2026 Nerou2。

本项目自有程序源代码、测试和构建脚本采用 [GNU GPL 第 3 版](LICENSE)，仅限此版本（`GPL-3.0-only`）。美术、模型、动画、语音、音乐、音效、字体和剧情文本等内容的使用范围见[素材与第三方内容](ASSET_RIGHTS.md)。

后续发布包中的自有代码沿用此许可。历史版本以发布时随附的许可为准。各版本对应的源码可在 [GitHub Releases](https://github.com/Nerou2/mahou-shoujo-escape-godot/releases) 的 Source code 中下载。

## 本地构建

安装对应版本的 Godot 导出模板，在工程目录用 PowerShell 7 运行以下命令。可通过 `-Godot` 指定 Godot 控制台程序路径。

```powershell
pwsh -File ./build-both.ps1
pwsh -File ./build-android.ps1
```

Windows 脚本会分别验证调试版和正式版，生成 `build/基地白盒.exe` 和 `build/发布版/逃出地下工厂.exe`。两个版本的存档相互独立。

Android 构建需要 Android SDK 和 JDK。脚本使用本机的签名密钥，生成 `build/手机版/逃出地下工厂.apk`。更新已有安装时需要沿用原签名。

## 可选扩展：月光工坊 ModForge

[`modforge/`](modforge/) 是 0.3.18 的可选 Mod 框架、11 个独立扩展和本地市场源码。它不参与主游戏构建，不包含游戏素材；每个扩展可在运行时单独启用/禁用。详见 [`modforge/README.md`](modforge/README.md)。
