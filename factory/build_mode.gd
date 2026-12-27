extends RefCounted

# Both Windows presets use release templates. Only the whitebox opts in to tools.
static func allows_tools() -> bool:
	return not OS.has_feature("public_release") and (OS.has_feature("whitebox") or OS.has_feature("editor"))
