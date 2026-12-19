# Mod 模板（复制我）

1. 复制整个 `_模板` 文件夹为 `02_源码/mods/你的id`
2. 改 `mod.json`：
   - `id`：英文/数字/`_`/`-`，全球唯一
   - `name`：显示名
   - `version`：`0.1.0`
   - `author` / `description` / `tags`
3. 改 `main.gd` 的 `api.add_tab("我的插件", ...)` 和 `_build()`
4. 打包：

```bat
node D:\ModForge\03_工具\make_mfmod.mjs D:\ModForge\02_源码\mods\你的id D:\ModForge\市场\插件\你的id.mfmod
```

5. 安装：
   - PC：复制到 `06_产物\PC\mods\`，重启游戏
   - 安卓：市场网页上传 `.mfmod`，游戏内「模组市场」→ 刷新 → 安装
   - 或游戏内「已安装 Mod」→「重新扫描/热加载」

完整教程见 `00_文档/Mod制作教程.md`。