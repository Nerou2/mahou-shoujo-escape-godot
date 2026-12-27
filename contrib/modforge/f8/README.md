# F8 控制面板

这是供《逃出地下工厂》0.04 编辑器和 Windows 白盒版使用的月光工坊模组。安装后可用 F8 检查角色状态、天赋与条例、装备、挣扎、敌人、游戏规则、法术和地图。标题页“社区模组”保留原有选项，F8 由月光工坊管理。正式版不会加载此模组。

## 构建

在 0.04 项目根目录打开 PowerShell，准备 Python 3.10 或更新版本、Git、Godot 4.7.2 编辑器和对应的 Windows 导出模板。把 Godot 控制台程序的完整路径赋给 $Godot。若命令行中可以直接运行 godot，则可用以下命令。

~~~powershell
$Godot = (Get-Command godot).Source
python .\contrib\modforge\f8\build.py --godot $Godot
~~~

默认输出为 `build/F8.mfmod`。可用 `--output` 更换输出文件，用 `--project` 指定另一个相同版本的源码目录。构建脚本只在临时目录应用补丁和编译脚本。可以直接从源码构建，无需已导出的游戏。

## 安装与启动

另行准备兼容 [EscapeModBridge v1](../README.md) 的月光工坊。下面假设框架入口在 `contrib/modforge/moonlight/entry.gd`。如果这份项目只有 F8，请先从月光工坊分支取得完整的 `moonlight` 目录，或把下面的路径改成已有框架目录。模组脚本拥有与游戏相同的权限，请只使用可信文件。

退出游戏，将 `F8.mfmod` 原样放到框架入口旁的 `mods` 目录。以下命令会建立该目录并复制模组。若已有同名旧包，请先移走。

~~~powershell
$forge = (Resolve-Path .\contrib\modforge\moonlight).Path
$entry = Join-Path $forge entry.gd
$mods = New-Item -ItemType Directory -Force -Path (Join-Path $forge mods)
Copy-Item .\build\F8.mfmod -Destination $mods.FullName
~~~

用 Godot 运行已导入的工程。

~~~powershell
& $Godot --path . -- "--modforge=$entry"
~~~

也可运行按项目根目录说明构建的 Windows 白盒版。

~~~powershell
& '.\build\基地白盒.exe' -- "--modforge=$entry"
~~~

- 按 F8 或点击悬浮按钮打开面板。再次按 F8 或 Esc 收起。在“面板设置”中可改键、隐藏按钮、切换暂停行为和管理三栏预设。部分操作只有进入对局后才可用。
- 按 F10 打开工坊，管理“F8 控制面板”。两个窗口会互相收起。禁用后面板停止工作，偏好保留。
- 启用、停用、更换文件或调整加载顺序后，请重启游戏。Godot 无法在当前进程中卸载已挂载的脚本资源包。如果其他模组覆盖相同脚本，可能发生冲突。

## 存档与限制

本模组沿用游戏当前版本的存档目录。面板偏好保存在 `user://modpanel.cfg`，持久设施布局保存在 `user://mod_scene_layouts/`。这里的 `user://` 指 Godot 为当前游戏版本分配的用户数据目录。备份测试存档时请同时保留布局文件。

禁用模组不会撤销已写入存档的变更。在包含自建设施或扩展背包格的对局中，请先备份存档。停用后读取这类存档时请另存到新栏位，避免丢失原来的布局或扩展格。地图传送不会检查落点安全。

## 源码与验证

面板及游戏脚本差异来自 [原有 F8 提交](https://github.com/Nerou2/mahou-shoujo-escape-godot/pull/17/commits/f65b3b2b4fcf004710ef8039197f09c1ea8f3a66)，以 [0.04 源码](https://github.com/Nerou2/mahou-shoujo-escape-godot/commit/cf290934b2933574468485ffbbedd488642956ed) 为基础，代码沿用项目的 [GPL-3.0-only](../../../LICENSE)。本次修订将启动和停用交给月光工坊，保留原项目的 `allows_tools()` 版本检查。没有修改项目自动加载列表、社区菜单或正式版的加载限制。

`modpanel/` 是面板源码，`game.patch` 是运行所需游戏脚本的统一差异文件。构建时，`build.py` 将这些差异应用到临时副本，提取 Godot 编译出的脚本和资源映射。运行时，`main.gd` 通过框架挂载它们，并刷新已被游戏引用的脚本。游戏目录中的原文件保持不变。

验收时先确认普通启动和正式版均无 F8 面板，再用上面的命令分别测试编辑器与白盒版。进入对局后在“角色状态”中切换移动倍率并恢复，检查 F8、F10、Esc 和暂停状态。最后在工坊禁用 F8，重启后确认面板不再出现。
