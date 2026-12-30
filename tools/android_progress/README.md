# 安卓进度请求协议 v1

第三方应用可查询游戏版本和支持的操作，或请求玩家打开进度导入、导出。玩家在游戏主菜单确认后，自行在系统文件选择器中选择文件。游戏只返回处理结果，进度文件和路径由玩家管理。接口不提供模组加载或外部脚本执行。

## 备份范围

在安卓标题页选择「存档管理」→「全部档案备份」。JSON 包含个人档、预设档、额外档案、各档案的天赋与开局配置，以及 24 个局内存档和对应的备用文件。导入会替换这些进度，可在此页面撤销。只迁移一个档案时仍可使用存档管理里的 ZIP 导入导出。

## 原版构建

默认沿用原构建方式，菜单内的本地进度导入、导出可以单独使用。启用第三方请求需使用 Windows 上的 Godot 4.7.2 非 Gradle 导出模板、原有 Android SDK、JDK 和 Python 3.10 以上版本。请先确认版本号和包名。构建开关对当前打包生效，不改动导出预设。

以下仅作构建说明。供维护者确认要在 APK 中开放第三方进度请求后，在工程根目录执行。

```powershell
pwsh -File ./build-android.ps1 -ProgressBridge
```

普通包为 逃出地下工厂.apk，启用联动后生成 逃出地下工厂-进度联动.apk。两个包使用同一应用 ID。

脚本先导出未签名的 APK，再用 javac 和 D8 编译本目录的两个 Java 源文件，新增 classes2.dex，在原清单中注册一个横屏的 RequestActivity。随后沿用原有对齐、签名及检查步骤。游戏包名、主 Activity、存档路径和签名配置不变，无需增加外部存储权限。直接从编辑器导出时不执行此步骤。

构建助手仅支持当前单 DEX、UTF-16 清单的 Godot 模板。模板不符或版本与 Wire.GAME 不一致时停止构建。后续升级请同时核对进度格式兼容性、游戏版本及主 Activity 类名。采用自有 Gradle 模板的维护者可以直接把两个 Java 文件加入应用源码，在 assets 中添加 progress_bridge.enabled 标记文件，并在 application 内声明以下 Activity，无需运行此打包步骤。

```xml
<activity android:name="org.junnyhui.progress.RequestActivity"
          android:exported="true" android:screenOrientation="landscape" />
```

## 第三方如何调用

以下示例仅说明调用方式。包名对应本项目当前安卓预设。请使用显式 Intent 并等待 Activity 结果。先调用 get_capabilities，仅在返回的方法列表包含目标操作时发起进度请求。

```java
Intent request = new Intent().setClassName(
    "org.mahou.escape.factory", "org.junnyhui.progress.RequestActivity");
request.putExtra("org.junnyhui.progress.REQUEST",
    "{\"protocol\":1,\"id\":\"req_000001\",\"method\":\"get_capabilities\"}");
startActivityForResult(request, 4702);
```

请求只带上述一个字符串 extra，内含 protocol、id、method 三个字段。使用紧凑的 ASCII JSON，最多 2048 个字符。id 长 8 至 64 个字符，首位用英文字母或下划线，其余可加数字。每次操作生成新的 id。不要附带路径、文件内容、URI、ClipData 或其他参数。

| method | 操作 | 成功时的 data |
| --- | --- | --- |
| get_capabilities | 查询当前可用方法 | methods 数组 |
| get_game_info | 查询游戏版本 | game 字符串 |
| import_progress | 玩家确认后选择文件，替换当前进度 | 空对象 |
| export_progress | 玩家确认后选择保存位置 | 空对象 |

查询请求由接入组件直接答复。进度请求会唤起主菜单，由玩家选择是否继续。已在游戏中或另有待处理请求时，调用方应等玩家回到标题页再操作。显示的调用包名仅供辨认。进度文件的选择与校验、导入、撤销都在游戏内完成。

## 返回与中断

收到 RESULT_OK 后，从 `org.junnyhui.progress.RESPONSE` 读取 JSON 字符串，核对 protocol 和 id 后再检查 status。以下为游戏版本查询成功时的返回示例。

```json
{"protocol":1,"id":"req_000002","status":"ok","data":{"game":"0.04"}}
```

只有 ok 表示请求成功。cancelled 表示玩家取消或拒绝，busy 表示暂时无法接单。还可能返回 timeout、failed、invalid、too_large、unsupported_version、unsupported_method 或 duplicate。接口不存在、调用被系统阻止、应用进程被回收、收到 RESULT_CANCELED 或无法匹配响应时，请回到游戏检查当前进度，不要自动重试写入。

## 联调建议

- 关闭构建开关时检查原版菜单本地导出、导入与撤销。
- 开启开关时检查查询、冷启动和热启动、拒绝、取消文件选择、允许后正常完成、运行中拒绝请求及重复请求。
- 检查导入导出回复不含路径或进度内容，进度请求不会跳过玩家确认。
