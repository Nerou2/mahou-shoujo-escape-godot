extends RefCounted

# Static fixtures have the same tree order for a given layout. Ground items use
# their inventory IDs and patrols use their own roster order.
static func _subjects(stage) -> Array:
	# Temporary props are rediscovered at their saved positions. They cannot
	# shift the persistent survey indices of fixtures or patrolling units.
	var nodes: Array = stage.get_tree().get_nodes_in_group(&"survey_fixtures").filter(func(n): return not n.has_meta(&"temporary_deployment"))
	nodes.append_array(stage.get_node("PatrolEncounter").saved_enemies())
	return nodes

static func _key(key, nodes: Dictionary, book):
	if key is Node:
		return nodes.get(key)
	if key is Resource:
		return -book.ids[key] if book.ids.has(key) else null
	return key

static func _resolve(token, nodes: Array, book):
	if token is int:
		return book.pool[-token] if token < 0 else nodes[token]
	return token

static func capture(stage, book) -> Dictionary:
	var q = stage.perception
	var mem = q.sight.room.memory
	var data := {"rows":mem._rows,"bounds":mem.explored_bounds,"restored":q.sight.restored,
		"known":[],"sensed":[],"order":[],"routes":stage.landmarks.routes.keys()}
	data.annotations = stage.annotations.capture(book)
	var subjects := _subjects(stage)
	var nodes := {}
	for i in subjects.size():
		nodes[subjects[i]] = i
	if q.selected >= 0:
		data.selected = _key(q.findings[q.selected].key,nodes,book)
	for name in ["known","sensed"]:
		for key in q.get(name):
			var token = _key(key,nodes,book)
			if token != null:
				data[name].append(token)
	for entry in q.findings:
		var token = _key(entry.key,nodes,book)
		if token != null:
			data.order.append([token,entry.bounds,entry.title,entry.detail,book.box_indices.get(entry.box,-1)])
	return data

static func restore(stage, book, data: Dictionary) -> void:
	var q = stage.perception
	var sight = q.sight
	var mem = sight.room.memory
	mem.restore(data.rows,data.bounds)
	sight.restored.assign(data.restored)
	for part in sight.restored:
		sight._restored_bounds.append(sight.Shapes.bounds(part).grow(0.001))
	sight._restored_area = Rect2()
	var nodes := _subjects(stage)
	var loose := {}
	for node in stage.pickups:
		if node.item:
			loose[node.item] = node
	for token in data.known:
		q.observe(_resolve(token,nodes,book))
	for pair in data.get("routes",[]):
		if pair is int and pair >= 0 and pair < (stage.ducts.size() >> 1):
			stage.remember_duct(pair)
	for token in data.sensed:
		q.sensed[_resolve(token,nodes,book)] = true
	for row in data.order:
		var key = _resolve(row[0],nodes,book)
		var box = stage.containers[row[4]] if row[4] >= 0 else null
		q._record_visible(key,row[1],row[2],row[3],loose.get(key),box,false)
	stage.annotations.restore(book,data.get("annotations",{}))
	sight.sync_exploration()
	q._world_dirty = true
	if data.get("selected") != null:
		var subject = _resolve(data.selected,nodes,book)
		if q.show_detail(q.indices.get(subject,-1)):
			return
	q._refresh_drawing()
