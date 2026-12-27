# SPDX-License-Identifier: GPL-3.0-only
extends RefCounted

const Mode := preload("res://factory/build_mode.gd")
static var panel_active := false

static func allows_tools() -> bool:
	return Mode.allows_tools()

static func allows_panel() -> bool:
	return panel_active and Mode.allows_tools()
