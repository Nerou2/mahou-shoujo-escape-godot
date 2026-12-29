extends SceneTree

# 循环加载次序之一：首个加载的产品脚本是 restraint.gd，它的常量 preload 了 restraint_traits.gd。
# 另两种次序见 verify_traits_load.gd、verify_body_load.gd。
const Binding := preload("res://player/restraint.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	if ok: return
	failures += 1
	push_error("Restraint load: " + message)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var kinds: Array = Binding.Kind.values()
	for kind in kinds:
		var row := Binding.Traits.row(kind)
		check(not row.is_empty(), "第 %d 种读不到表" % kind)
		check(row.family is int, "第 %d 种的 family 没换成枚举值" % kind)
		check(Binding.new(kind) != null, "第 %d 种造不出来" % kind)
	check(load("res://player/body_parts.gd") is Script, "body_parts 加载不出来")
	print("RESTRAINT LOAD %d kinds %d failures" % [kinds.size(), failures])
	quit(int(failures > 0))
