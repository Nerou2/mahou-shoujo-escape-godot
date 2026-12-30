extends RefCounted

# The host already uses logical window units. Only shrink a page if it would clip.
static func center(host: Control, page: Control, design_size := Vector2.ZERO) -> void:
	page.custom_minimum_size = design_size
	host.add_child(page)
	var fit := func():
		var extent := page.get_combined_minimum_size()
		if extent.x <= 0 or extent.y <= 0 or host.size.x <= 0 or host.size.y <= 0: return
		var ratio := host.size / extent
		page.size = extent
		page.scale = Vector2.ONE * minf(1.0, minf(ratio.x, ratio.y))
		page.position = ((host.size - extent * page.scale) * .5).round()
	host.resized.connect(fit)
	page.minimum_size_changed.connect(fit)
	fit.call()
