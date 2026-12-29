extends SceneTree

# 循环加载次序之一：首个加载的产品脚本是 restraint_traits.gd，它第一次读表时才 load restraint.gd。
# 另两种次序见 verify_restraint_load.gd、verify_body_load.gd。
const Traits := preload("res://player/restraint_traits.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	if ok: return
	failures += 1
	push_error("Traits load: " + message)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var binding: Script = load("res://player/restraint.gd")
	var kinds: Array = binding.Kind.values()
	for kind in kinds:
		check(not Traits.row(kind).is_empty(), "第 %d 种读不到表" % kind)
		check(Traits.of(kind, "lockable") in [0, 1], "第 %d 种的 lockable 越界" % kind)
		check(binding.new(kind) != null, "第 %d 种造不出来" % kind)
	check(load("res://player/body_parts.gd") is Script, "body_parts 加载不出来")
	print("TRAITS LOAD %d kinds %d failures" % [kinds.size(), failures])
	quit(int(failures > 0))
