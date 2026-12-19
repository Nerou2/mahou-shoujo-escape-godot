extends RefCounted

# Appearance-only aliases. Physical actors, server IDs, chat and ballots keep
# their original owners. In particular the copied player never changes.
var aliases = {}


func display(id):
	return aliases.get(id, id)


func _tint(room, id, shown):
	var line = room.identity_marks.get(id)
	if not is_instance_valid(line) or line.is_queued_for_deletion():
		return
	var actor = line.get_parent()
	if not is_instance_valid(actor) or actor.is_queued_for_deletion():
		return
	var color = room.player_color(shown)
	if line.default_color != color:
		line.default_color = color
	var material = color.lerp(Color.WHITE, .26)
	if actor.marker.self_modulate != material:
		actor.marker.self_modulate = material


func clear(game):
	if aliases.is_empty():
		return
	var room = game.room
	for id in aliases:
		_tint(room, id, id)
	aliases.clear()
	room.last_redraw = -1000


func sync(game):
	var d = game.data
	var mask = d.get("mask", {})
	if not game.active or d.get("phase", "") != "play" or not mask is Dictionary or mask.is_empty():
		clear(game)
		return
	var room = game.room
	var next = {}
	for id in mask:
		var shown = mask[id]
		if not id is int or not shown is int or id == shown:
			continue
		if not room.net.profiles.has(id) or not room.net.profiles.has(shown):
			continue
		if game.is_bound(id):
			continue
		next[id] = shown
	if next != aliases:
		for id in aliases:
			if not next.has(id):
				_tint(room, id, id)
		aliases = next
		room.last_redraw = -1000
	for id in aliases:
		_tint(room, id, aliases[id])


func paint(game):
	# A snapshot may precede a late join's identity ring, or a new roster may
	# remove a copied player just before the round state catches up.
	if not aliases.is_empty() or game.data.get("mask", {}):
		sync(game)
