extends RefCounted

static var panel_active := false

static func allows_panel() -> bool:
	return panel_active and allows_tools()


# Both Windows presets use release templates. Only the whitebox opts in to tools.
static func allows_tools() -> bool:
	return not OS.has_feature("public_release") and (OS.has_feature("whitebox") or OS.has_feature("editor"))
