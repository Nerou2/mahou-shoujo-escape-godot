extends SceneTree

# 循环加载次序之一：首个加载的产品脚本是 body_parts.gd，它经 restraint.gd 摸到 restraint_traits.gd。
# 另两种次序见 verify_restraint_load.gd、verify_traits_load.gd。
const Body := preload("res://player/body_parts.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	if ok: return
	failures += 1
	push_error("Body load: " + message)

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var kinds: Array = Body.Binding.Kind.values()
	for kind in kinds: check(not Body.Binding.Traits.row(kind).is_empty(), "第 %d 种读不到表" % kind)
	var body := Body.new()
	root.add_child(body)
	body.primary_family = Body.Binding.Family.LEATHER
	body.equip_binding(&"wrist", Body.Binding.Kind.HANDCUFFS)
	check(body.is_worn(&"wrist"), "表没接上：手铐戴不住")
	print("BODY LOAD %d kinds %d failures" % [kinds.size(), failures])
	quit(int(failures > 0))
