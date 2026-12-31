extends SceneTree

const Build := preload("res://player/talent_build.gd")
const Progress := Build.Progress
const Report := preload("res://factory/escape_report.gd")
const Bonus := Progress.Bonus
var folder := "user://coin_ledger_%d_%d" % [OS.get_process_id(),Time.get_ticks_usec()]
var checks := 0
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error("Coin ledger: "+label)

func _fixture(id: String) -> void:
	Progress.active_slot = 0
	Progress.profile_prefix = folder.path_join(id+"_")
	Progress.storage_path = Progress.profile_prefix+"progress.cfg"
	Build.storage_path = Progress.profile_prefix+"talents.cfg"

func _restart(preset := false) -> Progress:
	Progress.Ledger._fixed.clear()
	return Progress.new(preset)

func _state(p: Progress, balance: int, locked: bool, label: String) -> void:
	check(p.readable and p.archive.coins==balance and p.opening_locked()==locked,label)

func _new_profile(preset: bool) -> void:
	_fixture("new_"+str(preset))
	var p := Progress.new(preset)
	var balance := 80 if preset else 0
	_state(p,balance,false,"initial balance "+str(balance))
	check(not FileAccess.file_exists(Progress.profile_path(Progress.storage_path,preset)),"no settlement yet")
	p.archive.coins += 100
	p.check_balance()
	_state(p,balance+100,true,"keep changed balance before first settlement")
	_state(Progress.new(not preset),80-balance,false,"other profile unaffected in memory")
	var copy := _restart(preset)
	_state(copy,balance+100,true,"remember change before first settlement")
	copy.run_id = "first"
	check(copy.defeat_iron()>0,"first award after wallet edit")
	_state(_restart(preset),balance+100+7,true,"credit subsequent award normally")
	_state(Progress.new(not preset),80-balance,false,"other profile unaffected on disk")

func _legacy(delta: int) -> void:
	_fixture("legacy_"+str(delta))
	var cfg := ConfigFile.new()
	var archive := Progress.Pool.initial()
	archive.coins = 37
	cfg.set_value("escape","archive",archive)
	cfg.set_value("escape","credit",123)
	cfg.set_value("escape","awards",{"old":123})
	cfg.set_value("escape","settlements",{"old":{"coins":9}})
	check(cfg.save(Progress.storage_path)==OK,"write legacy profile")
	_state(Progress.new(false),37,false,"accept legacy balance without reconstructing old rewards")
	# Edit immediately after loading, before any game transaction can save a new baseline.
	check(cfg.load(Progress.storage_path)==OK,"read migrated profile")
	archive = cfg.get_value("escape","archive")
	archive.coins += delta
	cfg.set_value("escape","archive",archive)
	check(cfg.save(Progress.storage_path)==OK,"edit balance by %d"%delta)
	_state(_restart(),37+delta,true,"detect disk edit by %d"%delta)
	var copy := _restart()
	_state(copy,37+delta,true,"persist edited balance and lock")
	check(copy.credit==123 and copy.settlement("old").get("coins")==9,"preserve legacy progress")
	check(copy.draw_prizes(10).size()==10,"spend a disk edit")
	_state(_restart(),27+delta,true,"persist cost after disk edit")

func _edited_wallet() -> void:
	_fixture("spend")
	var p := Progress.new(false)
	p.run_id = "clean"
	var cargo := Progress.Cargo.new(Progress.Inventory.new(),&"exit")
	check(p.bank(cargo.earned(90),{},cargo,90),"legitimate deposit before edit")
	_state(p,6,false,"initial wallet")
	var stale := Progress.new(false)
	p.archive.coins = 9999
	check(p.draw_prizes(10).size()==10,"immediate ten draw after edit")
	_state(p,9989,true,"deduct ten from edited balance")
	var copy := _restart()
	_state(copy,9989,true,"reload ten draw")
	check(copy.archive.draws==10 and copy.archive.history.size()==10,"persist ten results")
	stale.archive.coins = 200
	check(stale.draw_prizes(1).is_empty(),"stale edit cannot overwrite newer results")
	_state(_restart(),9989,true,"retain newer spend")
	copy.archive.coins = 1
	check(copy.draw_prizes(10).is_empty(),"smaller edit cannot cover ten draws")
	check(copy.draw_prizes(1).size()==1,"spend final edited coin")
	_state(_restart(),0,true,"persist zero after single")
	copy.archive.coins = 15
	copy.run_id = "another"
	check(copy.defeat_iron()>0,"award in the same frame as an edit")
	_state(_restart(),23,true,"edited balance plus one reward")
	for invalid in [-1,1.5,"bad"]:
		copy.archive.coins = invalid
		copy.check_balance()
		_state(copy,23,true,"invalid wallet is not spendable")
	_state(_restart(),23,true,"valid balance survives invalid inputs")

func _profile_generation() -> void:
	_fixture("generation")
	var original := Progress.new(false)
	original.run_id = "first"
	check(original.defeat_iron()>0,"seed original generation")
	var cfg := ConfigFile.new()
	check(cfg.load(Progress.storage_path)==OK,"load generation fixture")
	cfg.set_value("escape","profile_id","1234567890abcdef1234567890abcdef")
	check(cfg.save(Progress.storage_path)==OK,"replace with same balance and revision")
	original.archive.coins += 1
	original.check_balance()
	var current := Progress.new(false)
	_state(current,7,false,"old generation cannot lock or update new wallet")
	check(current.draw_prizes(1).size()==1,"spend in replacement")
	var copy := _restart()
	_state(copy,6,false,"persist replacement balance")
	check(copy.profile_id==current.profile_id and not copy.profile_id.is_empty(),"persist identity on payment")

func _transactions() -> void:
	_fixture("transactions")
	var p := Progress.new(false)
	p.run_id = "normal"
	var cargo := Progress.Cargo.new(Progress.Inventory.new(),&"exit")
	var report := Report.new()
	root.add_child(report)
	report.present(p,cargo,90,0,true)
	check(not report.saved and report.coins==6 and p.archive.coins==0,"preview does not pay")
	report.present(p,cargo,90,0,false)
	check(report.saved and report.coins==6 and p.archive.coins==6,"first settlement")
	report.present(p,cargo,100,0,false)
	check(report.saved and report.coins==0 and p.archive.coins==6 and p.credit==cargo.earned(100),"replay pays only extra XP")
	report.free()
	check(p.defeat_iron()>0 and p.defeat_iron()==0,"iron award only once")
	var stale := Progress.new(false)
	check(p.draw_prizes(10).size()==10 and p.draw_prizes(1).size()==1,"ten draws and a single draw")
	check(stale.draw_prizes(1).is_empty(),"reject stale writer")
	# The first shipment leaves 0.75 coins, so the boss pays 8 after the 6-coin shipment.
	_state(stale,14,false,"stale writer pays nothing")
	_state(p,3,false,"legitimate transactions stay unlocked")
	var copy := _restart()
	_state(copy,3,false,"reload after stale write")
	check(copy.archive.draws==11 and copy.settlement("normal").get("coins")==6,"preserve draws and original shipment")

	var cfg := ConfigFile.new()
	check(cfg.load(Progress.storage_path)==OK,"read settlement history")
	var records: Dictionary = cfg.get_value("escape","settlements")
	records.normal.coins += 1
	cfg.set_value("escape","settlements",records)
	check(cfg.save(Progress.storage_path)==OK,"change only the historical payout")
	_state(_restart(),3,true,"detect history edit with unchanged balance")
	_state(_restart(),3,true,"remember history edit")

func _forged_summary() -> void:
	_fixture("summary")
	var p := Progress.new(false)
	p.run_id = "forged"
	var cargo := Progress.Cargo.new(Progress.Inventory.new(),&"exit")
	var summary := Progress.coin_fields(cargo,p.coin_reward(cargo,90))
	summary.coins = 999
	check(p.bank(cargo.earned(90),{},cargo,90,summary) and summary.coins==6,"correct forged quote before banking")
	_state(p,6,true,"bank original reward")
	check(p.bank(p.credit,{},cargo,90,summary),"repeat bank succeeds")
	var copy := _restart()
	_state(copy,6,true,"no duplicate payment")
	check(copy.settlement(p.run_id).get("coins")==6,"save only the true reward")

func _report_edit(field: String) -> void:
	_fixture(field)
	var p := Progress.new(false)
	p.run_id = field
	var cargo := Progress.Cargo.new(Progress.Inventory.new(),&"exit")
	var bound := 0
	if field=="bonus":
		var actor := preload("res://player/player.tscn").instantiate()
		actor.process_mode = Node.PROCESS_MODE_DISABLED
		root.add_child(actor)
		actor.body.equip_binding(&"mid_thigh",Bonus.Kind.BELT,false,true)
		cargo.bonus = Bonus.new(actor,90,false)
		actor.free()
		bound = cargo.bonus.coins
		check(bound>0,"nonzero bonus fixture")
		cargo.bonus.coins += 100
	var report := Report.new()
	root.add_child(report)
	report.present(p,cargo,90,0,false)
	var gross := 9+bound
	var expected := floori(gross*0.75)
	if field!="bonus": _state(p,expected,false,"clean settlement before "+field)
	match field:
		"balance": p.archive.coins -= 1
		"coins": report.coins += 100
		"gross": report.summary.gross_coins += 100
	await process_frame
	await process_frame
	check(report.saved and report.error.is_empty() and not report.retry.visible,"silent correction of "+field)
	check(report.coins==expected and report.summary.gross_coins==gross and report.paid_bonus==bound,"restore displayed "+field)
	if cargo.bonus: check(cargo.bonus.coins==bound,"restore bonus before settlement")
	var balance := expected-1 if field=="balance" else expected
	_state(p,balance,true,"detect "+field)
	report.present(p,cargo,90,0,false)
	check(report.saved and report.coins==0,"repeat settlement after "+field)
	report.free()
	var copy := _restart()
	_state(copy,balance,true,"persist exactly one payment after "+field)
	var row := copy.settlement(field)
	check(row.get("coins")==expected and row.get("gross_coins")==gross and row.get("bound")==bound,"preserve original history for "+field)

func run() -> void:
	if DirAccess.make_dir_absolute(folder)!=OK:
		push_error("Coin ledger: cannot create isolated save directory")
		quit(1)
		return
	for preset in [false,true]: _new_profile(preset)
	for delta in [1,-1]: _legacy(delta)
	_edited_wallet()
	_profile_generation()
	_transactions()
	_forged_summary()
	for field in ["balance","coins","gross","bonus"]: await _report_edit(field)
	for file in DirAccess.get_files_at(folder):
		check(DirAccess.remove_absolute(ProjectSettings.globalize_path(folder.path_join(file)))==OK,"clean fixture "+file)
	check(DirAccess.remove_absolute(ProjectSettings.globalize_path(folder))==OK,"clean fixture directory")
	print("COIN LEDGER ",checks," checks ",errors," errors")
	quit(int(errors>0))
