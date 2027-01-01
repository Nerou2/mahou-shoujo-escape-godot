# Mod 源码目录

> 本目录代码按 GPL-3.0-only 提供，见仓库根目录 `../../LICENSE`。

每个子目录是一个独立 Mod：

```
<id>/
├─ mod.json    # id / name / version / entry / tags
└─ main.gd     # extends Node，实现 mod_init(api)
```

打包：

```bash
node ../tools/make_mfmod.mjs <id> ../mods/<id>.mfmod
```

`mod.json` 最小字段：

```json
{
  "id": "my_mod",
  "name": "我的插件",
  "version": "1.0.0",
  "author": "你的名字",
  "description": "一句话说明",
  "game": "0.3.18",
  "api": 1,
  "entry": "main.gd",
  "tags": ["示例"]
}
```

`main.gd` 入口：

```gdscript
extends Node

var api

func mod_init(a) -> void:
	api = a
	api.add_tab("我的插件", func(page): _build(page))
	set_process(true)

func _build(page: VBoxContainer) -> void:
	var title := Label.new()
	title.text = "我的插件"
	page.add_child(title)
```

常用 API：`player()`、`body()`、`online()`、`find_one()`、`find_all()`、
`add_tab()`、`notify()`、`log()`、`save_json()`、`load_json()`、`cache_dir()`。
详见 `docs/Mod制作教程.md`。
