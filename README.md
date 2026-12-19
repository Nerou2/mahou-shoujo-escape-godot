# 魔法少女又白给了 · 逃出地下工厂

Godot 版游戏工程。使用 Godot 4.7.2 打开 `project.godot`，按 F5 运行。

[下载 Windows 正式版和 Android 安装包](https://github.com/Nerou2/mahou-shoujo-escape-godot/releases)

从 0.02fix2 起，局内存档、成长记录和天赋配置使用独立的 `g2_` 文件。首次进入从 1 级、0 经验和 12 点可用天赋开始。旧版存档保留在原目录，音量和显示设置沿用原配置。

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
