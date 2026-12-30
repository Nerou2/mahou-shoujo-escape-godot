extends SceneTree

# Keep the mobile canvas within its texture budget. Rebuild after the fabric bake.
const Sheets := {
	"legs": ["legs", "legs_black", "legs_navy"],
	"cuffs": ["ankle_cuffs", "ankle_cuffs_navy"],
	"shoes": ["high_heels", "high_heels_navy", "ankle_shackles"],
}

func _initialize() -> void:
	for dir in ["res://factory/art/", "res://factory/art/pearl/", "res://factory/art/skin/"]:
		if "--skin" in OS.get_cmdline_user_args() and not dir.ends_with("/skin/"):
			continue
		for key in Sheets:
			var path: String = dir + "standing_" + key + ".png"
			var atlas: Image
			for column in Sheets[key].size():
				var img := Image.load_from_file(ProjectSettings.globalize_path(dir + "portrait_" + Sheets[key][column] + ".png"))
				if not img or img.get_width() != 662:
					quit(1)
					return
				img.convert(Image.FORMAT_RGBA8)
				if column == 0:
					atlas = Image.create(662 * Sheets[key].size(), img.get_height(), false, Image.FORMAT_RGBA8)
					atlas.fill(Color.TRANSPARENT)
				if img.get_height() > atlas.get_height():
					quit(1)
					return
				atlas.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(662 * column, 0))
			if "--check" in OS.get_cmdline_user_args():
				var existing := Image.load_from_file(ProjectSettings.globalize_path(path))
				if not existing or existing.get_size() != atlas.get_size() or existing.get_data() != atlas.get_data():
					printerr("Stale atlas ", path)
					quit(1)
					return
			elif atlas.save_png(path) != OK:
				quit(1)
				return
			print(path, " ", atlas.get_size())
	quit()

