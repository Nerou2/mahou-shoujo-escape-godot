extends "res://factory/telekinesis.gd"

var stock


func _init(perception):
	super(perception)


func use(source: Variant, item: Actor.Item, destination: Variant) -> bool:
	if not (source is Fixture or source is Ground):
		return super.use(source, item, destination)
	var result = offer(source, item, destination)
	if result.is_empty() or not result.reason.is_empty():
		return false
	return stock.request(source, item, true, _granted.bind(source, item, destination))


func _granted(source: Variant, item: Actor.Item, destination: Variant) -> bool:
	return super.use(source, item, destination)
