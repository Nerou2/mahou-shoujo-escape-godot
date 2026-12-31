extends RefCounted

const Pool := preload("res://player/star_pool.gd")
const PAGE_SIZE := 128
const PITY := ["four","five","choice_due","tape_due","radiance"]

var _rng := RandomNumberGenerator.new()
var _line: String
var _prefix: String
var _pages := {}
var _dirty := {}

func _init(prefix: String, lineage: String) -> void:
	_line = lineage
	_prefix = prefix
	if _line.is_empty(): _rng.randomize()

func pull(archive: Dictionary, skins := []) -> Dictionary:
	# Standalone legacy profiles have no RPG save slots.
	if _line.is_empty(): return Pool.roll(archive,_rng,skins)
	# Replay the roll against this save's remaining skins, never a cached item ID.
	if not skins.is_empty():
		_rng.seed = ("%s/skins/%d" % [_line,archive.draws]).sha256_text().left(15).hex_to_int()
		return Pool.roll(archive,_rng,skins)
	var index: int = archive.draws
	var page := index / PAGE_SIZE
	if not _pages.has(page): _pages[page] = _read(page)
	var entries: Dictionary = _pages[page]
	if entries.has(index):
		var saved: Dictionary = entries[index]
		archive.draws += 1
		for key in PITY: archive[key] = saved[key]
		return {"id":saved.id,"stars":saved.stars}

	# Missing pages (including a transfer to another device) reproduce the same roll.
	_rng.seed = ("%s/%d" % [_line,index]).sha256_text().left(15).hex_to_int()
	var prize := Pool.roll(archive,_rng)
	# Keep the raw prize. The receiving save decides whether a tape becomes shards.
	var row := prize.duplicate()
	for key in PITY: row[key] = archive[key]
	entries[index] = row
	_dirty[page] = true
	return prize

func _path(page: int) -> String:
	return _prefix + "draw_%s_%d.cache" % [_line,page]

func _read(page: int) -> Dictionary:
	var path := _path(page)
	if not FileAccess.file_exists(path) or FileAccess.get_size(path)>262144: return {}
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.size() <= 32: return {}
	var payload := bytes.slice(32)
	if bytes.slice(0,32) != _digest(page,payload): return {}
	var entries = bytes_to_var(payload)
	return entries if entries is Dictionary else {}

func _digest(page: int, payload: PackedByteArray) -> PackedByteArray:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(("draw-v1/%s/%d/" % [_line,page]).to_utf8_buffer())
	ctx.update(payload)
	return ctx.finish()

# Only publish after the slot accepted both payment and rewards. A cache write
# failure cannot debit a second time or turn a retry into a different roll.
func flush() -> void:
	for page: int in _dirty:
		var path := _path(page)
		var temp := path + ".%d.tmp" % OS.get_process_id()
		var payload := var_to_bytes(_pages[page])
		var file := FileAccess.open(temp,FileAccess.WRITE)
		if not file: continue
		var written := file.store_buffer(_digest(page,payload)) and file.store_buffer(payload)
		file.close()
		if not written or DirAccess.rename_absolute(temp,path) != OK:
			DirAccess.remove_absolute(temp)
	_dirty.clear()
