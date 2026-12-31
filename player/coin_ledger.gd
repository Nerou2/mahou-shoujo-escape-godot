extends RefCounted

# Keep each open window's balance independent of other revisions of the same profile.
static var _fixed := {}
const Session := preload("res://player/save_session.gd")
var session: Session
var path: String
var profile_id := ""
var _key: String:
	get: return path + "|" + profile_id
var _balance: int

func _init(file: String, game: Session = null) -> void:
	path = file
	session = game

func load_config(cfg: ConfigFile) -> Error:
	return session.read(cfg,"progress") if session else cfg.load(path)

func _lock() -> void:
	if session: session.wallet_fixed = true
	else: _fixed[_key] = true

func locked() -> bool:
	return session.wallet_fixed if session else _fixed.has(_key)

func remember(amount: int) -> void:
	_balance = ~amount

func saved_balance() -> int:
	return ~_balance

# The digest covers only coin fields. Old runs may lack a breakdown, and
# replaying a slot is allowed to append experience and tape awards.
static func _digest(records: Dictionary) -> String:
	var ids := records.keys()
	ids.sort()
	var parts := PackedStringArray()
	for id in ids:
		var row = records[id]
		if row is Dictionary and row.has("coins"):
			parts.append(str([id,row.coins,row.get("gross_coins"),row.get("bound"),
				row.get("alert_bonus"),row.get("relic_coins"),row.get("custody_bonus")]))
	return "\n".join(parts).sha256_text()

func stamp(config: ConfigFile, amount: int, records: Dictionary) -> void:
	config.set_value("wallet","balance",~amount)
	config.set_value("wallet","fixed",locked())
	config.set_value("escape","balance_check",str(amount,locked()).sha256_text())
	config.set_value("wallet","receipt",_digest(records))

func read(config: ConfigFile, wallet: Dictionary, records: Dictionary) -> void:
	# Establish a legacy baseline without inferring old rewards from today's rates.
	if config.has_section("wallet") or config.has_section_key("escape","balance_check"):
		var code = config.get_value("wallet","balance",0)
		var fixed = config.get_value("wallet","fixed",-1)
		var receipt = config.get_value("wallet","receipt","")
		var proof = config.get_value("escape","balance_check","")
		if fixed is bool and fixed: _lock()
		if code is int and code < 0 and fixed is bool and proof == str(~code,fixed).sha256_text():
			if wallet.get("coins") is int and wallet.coins == ~code and fixed == locked() and receipt == _digest(records): return
			# Keep valid edits spendable. Only repair a structurally invalid wallet.
			if not wallet.get("coins") is int or wallet.coins < 0:
				wallet.coins = ~code
				if config.has_section_key("escape","archive"): config.set_value("escape","archive",wallet)
		_lock()
	if wallet.get("coins") is int and wallet.coins >= 0:
		stamp(config,wallet.coins,records)
		save(config)

# A late display edit must never write the old window's inventory over a newer save.
func mark() -> void:
	if locked(): return
	_lock()
	var config := ConfigFile.new()
	var status := load_config(config)
	if status == ERR_FILE_NOT_FOUND and profile_id.is_empty():
		config.set_value("wallet","fixed",true)
		save(config)
	elif status == OK and config.has_section("escape") and config.get_value("escape","profile_id","") == profile_id:
		var wallet = config.get_value("escape","archive",{"coins":0})
		var records = config.get_value("escape","settlements",{})
		if wallet is Dictionary and records is Dictionary: read(config,wallet,records)

static func _matches(config: ConfigFile, written: ConfigFile) -> bool:
	for section in ["escape","wallet"]:
		var keys := ["archive","settlements","balance_check","profile_id"] if section == "escape" else ["balance","fixed","receipt"]
		for key in keys:
			var present := config.has_section_key(section,key)
			if written.has_section_key(section,key) != present: return false
			if present and written.get_value(section,key) != config.get_value(section,key): return false
	return true

func save(config: ConfigFile, immediate := false) -> bool:
	if session: return session.store("progress",config,immediate)
	var temp := path + ".%d.tmp" % OS.get_process_id()
	if config.save(temp) != OK: return false
	var written := ConfigFile.new()
	if written.load(temp) == OK and _matches(config,written) \
			and DirAccess.rename_absolute(ProjectSettings.globalize_path(temp),ProjectSettings.globalize_path(path)) == OK:
		return true
	DirAccess.remove_absolute(ProjectSettings.globalize_path(temp))
	return false
