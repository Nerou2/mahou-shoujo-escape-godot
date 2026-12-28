extends "res://tools/verify_touch.gd"

const Build := preload("res://player/talent_build.gd")
const Skills := Build.Skills
const Progress := Build.Progress
const Slots := preload("res://factory/save_slots.gd")
const Loot := preload("res://factory_loot.gd")
const Report := preload("res://factory/escape_report.gd")
const Menu := preload("res://factory/talent_menu.gd")
const Spell := preload("res://player/spell.gd")
const NoiseCheck := preload("res://tools/verify_noise.gd")

func click(button: Control) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = button.get_global_rect().get_center()
	for down in [true,false]:
		ev.pressed = down
		root.push_input(ev,true)

func starter_profile() -> void:
	var fresh := Progress.new()
	check(fresh.level == 1 and fresh.budget == 12 and fresh.tapes.is_empty() and fresh.archive.coins == 0, "normal profile starts at level one")
	var p := Progress.new(true)
	check(p.readable and p.level == 18 and p.credit == 17 * Progress.PER_LEVEL and p.budget == 29, "starter: level and budget")
	for id in Skills.NAMES:
		var rank := 2 if id in Skills.COMMON else (1 if id in Skills.UNCOMMON else 0)
		check(p.skill_level(id) == rank, "starter: rank " + str(id))
	check(p.archive.coins == 80 and p.archive.vouchers == 3 and p.archive.common_vouchers == 0, "starter: currency")
	check(p.choose(&"luck",true) and p.draw_prizes(1).size() == 1, "starter: spend voucher and coin")
	check(p.bank(p.credit + 100), "starter: bank")
	var saved := Progress.new()
	check(p.credit == 17100 and p.skill_level(&"luck") >= 1 and p.archive.draws == 1, "preset transactions stay playable")
	var loaded := Progress.new(true)
	check(loaded.credit == p.credit and loaded.archive == p.archive and loaded.tapes == p.tapes,"preset transactions survive reload")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Progress.profile_path(Progress.storage_path,true)))
	check(saved.credit == 0 and saved.archive == fresh.archive and saved.tapes.is_empty() and not FileAccess.file_exists(Progress.storage_path), "preset leaves personal progress untouched")

func profile() -> void:
	var p := Progress.new()
	p.run_id = "test"
	var bag := Progress.Inventory.new()
	for i in 3:
		check(bag.receive(Loot.recording(&"home",1),bag.Slot.LEFT_HAND,1),"tape stack")
	bag.move_pocket_item(bag.Slot.LEFT_HAND,bag.Slot.size(),1)
	for id in [&"home",&"swift",&"home"]:
		check(bag.receive(Loot.recording(id,1),bag.Slot.RIGHT_HAND,1),"mixed tape stack")
	var cargo := Progress.Cargo.new(bag,&"exit")
	check(cargo.recordings=={&"home":5,&"swift":1} and cargo.score==0,"inventory and backpack")
	var report := Report.new()
	root.add_child(report)
	report.present(p,cargo,0,0,true)
	check(p.tapes.is_empty(),"preview")
	check(report.tally==0 and report.settled==0 and report.shown_xp==report.before,"report: starts before tally")
	menu_key(KEY_SPACE)
	check(report.settled==1.0 and report.shown_xp==report.target and p.tapes.is_empty(),"report: skip only advances presentation")
	report.present(p,cargo,0,0,false)
	check(report.saved and p.skill_level(&"home")==2 and p.skill_level(&"swift")==1,"successful settlement")
	var again := Progress.new()
	again.run_id = "test"
	check(again.bank(again.credit,cargo.recordings) and again.tapes[&"home"]==5,"no double credit")
	check(again.bank(again.credit,{&"home":6}) and again.tapes[&"home"]==6,"replay only pays difference")
	check(again.bank(18000), "save former level cap")
	again = Progress.new()
	check(again.level == 19 and again.budget == 30 and Progress.xp_label(again.credit) != "已满级", "former cap continues to earn XP")
	again.run_id = "next"
	check(again.bank(19000) and again.level == 20 and again.budget == 31, "advance past former cap")
	again.run_id = "more"
	var all := {}
	for id in Skills.NAMES: all[id]=13
	check(again.bank(Progress.LIMIT,all),"credit to cap")
	check(Progress.LIMIT == 39000 and Progress.level_at(38999) == 39 and again.level == 40 and again.budget == 51, "last level threshold")
	check(not again.bank(39001) and Progress.new().credit == 39000, "reject credit above cap")
	again.run_id = "max"
	check(again.bank(Progress.LIMIT,{&"home":3}) and again.gains({&"home":3}).is_empty(),"tapes at xp cap")
	for i in 15:
		check(Skills.level(i)==(0 if i==0 else (1 if i<5 else (2 if i<13 else 3))),"thresholds")
	for i in 11:
		check(Skills.level(i,&"wave")==int(i>=1)+int(i>=4)+int(i>=9),"uncommon thresholds")
	check(again.tapes[&"wave"]==9 and Skills.progress(3,&"wave")=="2 / 3" and Skills.progress(4,&"wave")=="0 / 5","uncommon progress and cap")
	for i in 8:
		check(Skills.level(i,&"toes")==int(i>=1)+int(i>=3)+int(i>=6),"rare thresholds")
	check(again.tapes[&"toes"]==6 and Skills.progress(3,&"toes")=="0 / 3","rare progress and cap")
	cargo.recordings = all
	report.present(p,cargo,0,0,true)
	for i in 4: await process_frame
	check(report.tapes.get_child_count()==all.size() and report.tapes.size.y>report.tape_scroll.size.y,"large tape report wraps")
	report.tape_scroll.scroll_vertical = 10000
	await process_frame
	check(report.tape_scroll.scroll_vertical>0 and report.tapes.get_child(-1).get_global_rect().end.y<=report.tape_scroll.get_global_rect().end.y+1,"last tape reachable")
	var bottom := report.tape_scroll.scroll_vertical
	tap(report.detail)
	for i in 4: await process_frame
	check(report.expanded and not report.restart.visible and report.shown_xp==report.target,"report: detail finishes count without leaving")
	check(report.tape_scroll.scroll_vertical==0 and report.previous.disabled and not report.following.disabled,"report: first detail page")
	var shoulder := InputEventJoypadButton.new()
	shoulder.button_index = JOY_BUTTON_RIGHT_SHOULDER
	shoulder.pressed = true
	root.push_input(shoulder,true)
	shoulder.pressed = false
	root.push_input(shoulder,true)
	await create_timer(.23).timeout
	check(report.tape_scroll.scroll_vertical == 270,"report: pad page keeps one line for orientation")
	menu_key(KEY_END)
	check(report.following.disabled and report.tape_scroll.scroll_vertical>0,"report: End reveals last cargo")
	menu_key(KEY_HOME)
	check(report.previous.disabled and report.tape_scroll.scroll_vertical==0,"report: Home reveals first cargo")
	menu_key(KEY_ESCAPE)
	for i in 5: await process_frame
	check(not report.expanded and report.detail.has_focus() and report.restart.visible,"report: close returns to summary")
	check(not report.tape_scroll.get_global_rect().intersects(report.detail.get_global_rect()),"report: compact width restored")
	check(report.tape_scroll.scroll_vertical==bottom,"report: compact scroll preserved")
	var failed := Progress.new()
	failed.readable = false
	failed.run_id = "failed-reward"
	report.present(failed,cargo,0,0,false)
	report._leave(false)
	check(report.retry.visible and report.pending_exit==0,"report: protect unsaved reward")
	menu_key(KEY_ESCAPE)
	check(report.pending_exit==-1 and report.retry.has_focus(),"report: escape cancels discard")
	report.present(p,Progress.Cargo.new(Progress.Inventory.new(),&"exit"),0,0,true)
	check(not report.detail.visible and not report.retry.visible,"report: empty preview clears stale controls")
	report.free()

func menu_key(code: Key) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.physical_keycode = code
	for down in [true, false]:
		key.pressed = down
		root.push_input(key, true)

func skill_page() -> void:
	var menu := Menu.new()
	root.add_child(menu)
	await process_frame
	var page = menu.skill_panel
	check(page != null and menu.skill_button.button_pressed and not menu.allocation.visible, "skills open first")
	menu._close_skills()
	menu._open_skills()
	page = menu.skill_panel
	page._open_group(1)
	page._open_group(0)
	await create_timer(.32).timeout
	check(menu.page_line.position.x == menu.skill_button.position.x + 16, "quick return restores page marker")
	check(page.group_line.position.x == page.tabs[0].position.x + 16, "quick return restores category marker")
	var budget_rect := menu.pool.get_global_rect()
	check(menu.pool.is_visible_in_tree() and not budget_rect.intersects(page.capacity.get_global_rect()), "talent budget separate from skill slots")
	check(not page.plus.visible and not page.minus.visible, "fresh profile: hide unused slot purchases")
	check(page.empty.visible and not page.switches[0].visible and page.progress.text.ends_with("0 / 1") and page.goal.text == "→ 学会", "fresh profile previews locked skills without actions")
	click(page.compare)
	menu_key(KEY_ESCAPE)
	check(not page.compare.button_pressed and page.summary.visible and page.compare.has_focus() and not menu.is_queued_for_deletion(), "escape closes comparison first")
	page.rows[0].grab_focus()
	menu_key(KEY_DOWN)
	check(page.choice == 1 and page.title.text == Skills.NAMES[&"swift"], "direction updates preview")
	tap(page.next_button)
	await process_frame
	check(menu.skill_panel == null and menu.allocation.visible and menu.allocation_button.button_pressed and
			not menu.skill_button.button_pressed and menu.plus[0].has_focus(), "next opens talent allocation")
	check(menu.pool.is_visible_in_tree() and menu.pool.get_global_rect() == budget_rect, "talent budget stays anchored across tabs")
	check(not menu.site_controls.visible and menu.site_hint.visible, "allocation: hide idle site controls")
	click(menu.details_buttons[0])
	check("→" in menu.previews[0].text and not "→" in menu.previews[1].text, "allocation: preview only expanded attribute")
	click(menu.details_buttons[0])
	var initial_y := menu.numbers[0].position.y
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.position = menu.plus[0].get_global_rect().get_center()
	press.pressed = true
	root.push_input(press,true)
	check(menu.build.points.x == 1, "allocation: apply on press")
	await create_timer(.65).timeout
	var held := menu.build.points.x
	check(held >= 2 and held < 10, "allocation: holding repeats")
	press.pressed = false
	root.push_input(press,true)
	await create_timer(.18).timeout
	check(menu.build.points.x == held and menu.repeat_timer.is_stopped(), "allocation: release stops without extra step")
	check(menu.numbers[0].position.y == initial_y, "allocation: repeated value changes settle on the original baseline")
	check(menu.site_controls.visible, "allocation: spending a pair reveals site controls")
	menu._adjust(0,-held)
	var motion := InputEventMouseMotion.new()
	motion.position = menu.steps[24].get_global_rect().get_center()
	root.push_input(motion,true)
	await process_frame
	check("5 点" in menu.previews[2].text and "→" in menu.previews[2].text and menu.build.points.z == 0, "track: hover previews target and benefit before purchase")
	click(menu.steps[24])
	check(menu.build.points.z == 5 and menu.build.remaining() == 7, "track: one click to first milestone")
	click(menu.steps[9])
	check(menu.build.points.x == 0, "track: cannot overspend")
	click(menu.steps[21])
	check(menu.build.points.z == 2 and menu.build.remaining() == 10, "track: refund to exact step")
	click(menu.steps[24])
	click(menu.base_buttons[0])
	check(menu.base_names[0].visible and not menu.hint_panel.visible, "base spell focus reveals its name")
	click(menu.spell_buttons[1])
	click(menu.spell_buttons[3])
	check(menu.build.used_slots() == 5 and not menu.spell_buttons[0].toggle_mode, "spell grid: fill slots")
	click(menu.plus[2])
	press.position = menu.minus[2].get_global_rect().get_center()
	press.pressed = true
	root.push_input(press,true)
	await create_timer(.56).timeout
	press.pressed = false
	root.push_input(press,true)
	check(menu.build.points.z == 5 and menu.build.used_slots() == 5 and not menu.minus[2].tooltip_text.is_empty(), "held refund stops before removing spells")
	click(menu.steps[20])
	check(menu.build.points.z == 5 and menu.build.used_slots() == 5, "track: preserve equipped spells")
	click(menu.spell_buttons[0])
	check(menu.slots.text.contains("差 1 栏") and menu.preview_spell == 0, "spell: selected shortfall beside meter")
	check(menu.build.used_slots() == 5 and menu.hint_panel.visible, "spell grid: inspect unavailable spell without changing selection")
	click(menu.spell_buttons[1])
	click(menu.spell_buttons[3])
	menu._adjust(2,-5)
	menu.build.progress.tapes = {&"swift": 13, &"eye": 7, &"affinity": 4, &"luck": 3}
	check(menu.build.set_skill(&"affinity", true), "partly equipped profile")
	tap(menu.skill_button)
	await process_frame
	page = menu.skill_panel
	var affinity = page.ids.find(&"affinity")
	check(page.choice == affinity and page.rows[affinity].has_focus() and page.shortcuts[affinity].visible, "open at equipped uncommon skill")
	check(page.progress.text.ends_with("0 / 5") and page.goal.text == "→ 3 级" and page.status.text.contains("2 级"), "uncommon tape requirement")
	tap(page.tabs[0])
	await process_frame
	check(page.choice == 1 and page.progress.text == "已满级" and page.goal.text.is_empty(), "first learned skill on tab")
	tap(page.switches[2])
	check(page.choice == 2 and page.progress.text.ends_with("2 / 8") and page.goal.text == "→ 3 级" and menu.build.skills.size() == 1, "insufficient slots still allow preview")
	check(page.switches[2].text == "差 1 栏", "selected unavailable action shows shortfall")
	tap(page.detail_action)
	check(menu.build.extra_slots == 1 and not menu.build.skill(&"eye") and page.detail_action.text == "装上", "detail: buy exactly missing slots without equipping")
	tap(page.detail_action)
	check(menu.build.skill(&"eye") == 2 and page.detail_action.text == "卸下", "detail: equip selected skill")
	tap(page.detail_action)
	tap(page.minus)
	check(menu.build.extra_slots == 0 and not menu.build.skill(&"eye"), "detail: remove and refund")
	tap(page.shortcuts[affinity])
	check(page.shortcuts[affinity].button_pressed, "selected shortcut stays marked")
	check(page.choice == affinity and page.rows[affinity].has_focus() and menu.build.skill(&"affinity") == 2, "shortcut changes group without removing skill")
	tap(page.tabs[0])
	check(page.choice == 2, "remember selection across groups")
	tap(page.rows[1])
	menu_key(KEY_RIGHT)
	check(page.switches[1].has_focus(), "right reaches learnable action")
	menu_key(KEY_ENTER)
	check(menu.build.skill(&"swift") == 3 and page.shortcuts[1].visible, "keyboard equip")
	menu_key(KEY_LEFT)
	check(page.rows[1].has_focus(), "left returns to skill")
	tap(page.switches[1])
	check(not menu.build.skill(&"swift") and not page.shortcuts[1].visible, "touch unequip")
	tap(page.tabs[2])
	check(page.ids[page.choice] == &"luck" and page.progress.text.ends_with("0 / 3") and page.goal.text == "→ 3 级", "rare tab starts at learned skill with correct threshold")
	tap(menu.allocation_button)
	await process_frame
	check(menu.allocation.visible and menu.skill_panel == null and menu.build.skill(&"affinity") == 2, "tab keeps skills")
	tap(menu.skill_button)
	await process_frame
	check(menu.skill_panel.ids[menu.skill_panel.choice] == &"luck", "return restores rare preview")
	tap(menu.allocation_button)
	await process_frame
	click(menu.steps[9])
	var site: StringName = menu.build.SENSITIVE_SITES.keys()[0]
	menu._adjust_sensitive(site,3)
	tap(menu.distribute)
	check(menu.build.sensitivity[site] == 3 and menu.build.sensitivity_remaining() == 0 and not menu.save_button.disabled, "distribution preserves assigned points")
	click(menu.steps[1])
	check(menu.build.sensitivity_remaining() < 0 and not menu.distribute.visible and menu.save_button.disabled, "excess requires manual refund")
	menu.free()

func packed_page() -> void:
	for count in [2,5]:
		var preview := Menu.new()
		preview.build.progress.tapes[&"miracle"] = count
		root.add_child(preview)
		preview._open_skills()
		var panel = preview.skill_panel
		panel._jump(panel.ids.find(&"miracle"))
		check(panel.progress.text==("击败铁男　1 / 2" if count==2 else "击败铁男　2 / 3"),"transformation progress within rank "+str(count))
		preview.free()
	var menu := Menu.new()
	var build := menu.build
	build.progress.credit = Progress.LIMIT
	check(build.capacity() == 3 and not build.adjust_slots(16) and build.remaining() == 51, "reject bulk purchase beyond 18")
	check(build.adjust_slots(14) and build.capacity() == 17, "reach 17 skill slots")
	for id in Skills.NAMES:
		build.progress.tapes[id] = Skills.thresholds(id).back()
		build.set_skill(id, true)
	root.add_child(menu)
	menu._open_skills()
	await process_frame
	var page = menu.skill_panel
	check(not page.plus.disabled, "18th slot is available")
	tap(page.plus)
	check(build.capacity() == 18 and build.remaining() == 36 and page.plus.disabled, "18 total slots including base")
	tap(page.plus)
	check(not build.adjust_slots(1) and build.capacity() == 18 and build.remaining() == 36, "no nineteenth slot or charge")
	click(page.minus)
	check(build.capacity() == 17 and not page.plus.disabled and build.remaining() == 37, "refunding reopens slot purchase")
	click(page.plus)
	for i in 3:
		menu._adjust(i, 10)
	check(build.points == Vector3i(10,10,10) and build.remaining() == 6 and build.capacity() == 18, "reserve six points for extra spell slots")
	check(Skills.valid(build.skills,15) and not Skills.valid(build.skills,16), "strict limit on new configurations")
	var end := 0.0
	var equipped := 0
	for i in page.shortcuts.size():
		var shortcut: Button = page.shortcuts[i]
		if not shortcut.visible: continue
		equipped += 1
		check(shortcut.position.x >= end and shortcut.get_rect().end.x < 924, "full loadout keeps each shortcut clear of its neighbors and cancel")
		end = shortcut.get_rect().end.x
	check(equipped == build.skills.size() and equipped > 5 and page.plus.disabled, "compact loadout and talent cap")
	for i in page.rows.size():
		page._jump(i)
		await process_frame
		var id: StringName = page.ids[i]
		check(page.title.text == Skills.NAMES[id] and page.rows[i].has_focus(), "review skill " + str(id))
		if id == &"miracle":
			check(build.skill(id)==3 and not build.skills.has(id) and not page.detail_action.visible and page.switches[i].disabled and page.status.text.contains("自带"),"innate transformation at full capacity")
		if id == &"stride":
			check(page.summary.text.contains("50%") and page.summary.text.contains("摔倒"), "stride: rank three shows both savings and fall prevention")
		if id == &"bolt_mastery":
			check(id in Skills.COMMON and Skills.COST[id] == 1, "bolt mastery is common and costs one slot")
			var tape := Loot.recording(id,1)
			check(tape.inspect_model != null and tape.rarity == Loot.Item.Rarity.COMMON, "bolt mastery inspection model and tape rarity")
		if id in [&"plumber",&"bolt_mastery",&"ever_sight",&"charged_burst",&"miracle"]:
			check(page.rows[i].get_rect().end.y < 740 and page.switches[i].get_rect().end.y < 740, str(id) + " row clears loadout")
			check(page.icons[i].region.end.x <= page.icons[i].atlas.get_width(), str(id) + " icon inside atlas")
		if id == &"projection":
			check(page.inherited_effects.visible and page.inherited_effects.text == Skills.rank_effect(id,1) + "\n" + Skills.rank_effect(id,2), "projection retains duration and placement at rank three")
		if page.inherited_effects.visible:
			check(page.inherited_effects.position.y >= 345 + page.summary.get_minimum_size().y and page.inherited_effects.position.y + page.inherited_effects.get_minimum_size().y <= 607, "compact effects fit " + str(id))
		for n in 3:
			var label: Label = page.descriptions[n]
			check(label.size.y <= 108 and label.accessibility_name == Skills.rank_effect(id,n+1), "rank fits " + str(id))
			if id == &"current":
				check(page.note.text.contains("震动装备") and label.text == "%d%%" % roundi(100 * Skills.CONVERSION[n+1]), "source and conversion rate")
				check(label.accessibility_name.contains("震动装备") and label.accessibility_name.contains(label.text), "standalone conversion description")
			else:
				check(label.text == Skills.rank_effect(id,n+1) and label.horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT, "restore rank text " + str(id))
		if Skills.CONTEXT.has(id):
			check(page.note.text == Skills.CONTEXT[id] and Skills.description(id,1) == page.note.text + page.descriptions[0].text, "shared condition " + str(id))
	tap(page.next_button)
	await process_frame
	for i in 3:
		tap(menu.spell_plus)
		check(build.extra_spell_slots == i+1 and build.remaining() == 4-2*i, "single tap buys exactly one spell slot")
	check(build.spell_capacity() == 13 and build.remaining() == 0 and build.sensitivity_budget() == 25, "three purchases complete the max build")
	check(menu.spell_plus.disabled and not build.adjust_spell_slots(1), "no fourth purchase")
	for i in [0,1,2,3,4,5,6,7]: tap(menu.spell_buttons[i])
	check(build.used_slots() == 13 and menu.spell_minus.disabled and not build.adjust_spell_slots(-1), "occupied bonus slots cannot be refunded")
	tap(menu.spell_buttons[7])
	tap(menu.spell_minus)
	check(build.spell_capacity() == 12 and build.remaining() == 2 and build.used_slots() == 11, "only refund empty slots")
	menu.free()

func old_loadout() -> Dictionary:
	var learned := {}
	for id in [&"home",&"swift",&"eye",&"sense",&"reserve",&"breath",&"blade",&"power",&"affinity",&"current",&"focus"]:
		learned[id] = 2
	return learned

func legacy_profile() -> void:
	var path := Build.storage_path
	Build.storage_path += ".old"
	var config := ConfigFile.new()
	config.set_value("build", "extra_slots", 16)
	config.set_value("build", "skills", old_loadout().keys())
	config.set_value("sensitivity", "thigh_root", 5)
	config.set_value("sensitivity", "sole", 3)
	check(config.save(Build.storage_path) == OK, "older settings fixture")
	var build := Build.new()
	check(build.capacity() == 18 and build.remaining() == 36 and Skills.cost(build.skills) == 18, "legacy profile refunds one talent point")
	check(build.skill(&"current") > 0 and build.skill(&"focus") > 0 and build.progress.skill_level(&"current") == 3, "keep earlier picks and later skills that fit without losing tapes")
	check(build.sensitivity[&"thigh_root"] == 5 and build.sensitivity[&"sole"] == 2 and build.sensitivity_remaining() == 0, "only trim excess sensitivity")
	check(build.extra_spell_slots == 0 and build.save() and Build.new().skills == build.skills, "capped profile round trip")
	check(build.adjust_spell_slots(3), "bonus slots without attribute points")
	build.equip(Build.DECOY,true)
	build.adjust_sensitivity(&"sole",3)
	check(build.save(), "save bonus spell slots")
	var restored := Build.new()
	check(restored.spell_capacity() == 3 and restored.used_slots() == 3 and restored.sensitivity_remaining() == 0, "restore bonus slots before sensitivity and spells")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Build.storage_path))
	Build.storage_path = path

func legacy_run() -> void:
	var stage = load(Slots.DEBUG_MAP).instantiate()
	var original = stage.get_node("Player").build
	original.points = Vector3i.ZERO
	original.extra_slots = 17
	original.skills = old_loadout()
	original.skills.erase(&"affinity")
	original.skills.merge({&"stride":2, &"affinity":2, &"luck":3})
	original.sensitivity.assign({&"thigh_root":5, &"sole":3})
	root.add_child(stage)
	current_scene = stage
	await physics_frame
	var data: Dictionary = bytes_to_var(var_to_bytes(stage.RunState.capture(stage)))
	check(not Slots._can_restore(data), "reject a current run above the cap")
	data.build.erase("skill_revision")
	data.build.erase("extra_spell_slots")
	check(Slots._can_restore(data), "old over-cap run remains readable")
	if not Slots.load_run(self, data):
		check(false, "load legacy run")
		return
	await scene_changed
	await physics_frame
	if not current_scene or has_meta(&"load_error"):
		check(false, "legacy map must regenerate")
		return
	var restored = current_scene.player.build
	check(restored.capacity() == 18 and restored.remaining() == 36 and Skills.cost(restored.skills) == 18, "legacy run restores within cap")
	check(restored.skill(&"stride") == 2 and restored.skill(&"current") == 2 and not restored.skill(&"focus") and restored.sensitivity_remaining() == 0, "preserve recorded ranks and allocation")
	check(restored.skill(&"affinity") == 2 and restored.skill(&"luck") == 3, "retain map and loot skills before other skills")
	check(Slots._can_restore(current_scene.RunState.capture(current_scene)), "next save has a valid current loadout")

func menu_flow() -> void:
	var menu := Menu.new()
	root.add_child(menu)
	await process_frame
	click(menu.skill_button)
	await process_frame
	var panel = menu.skill_panel
	check(panel!=null and panel.visible and panel.rows.size()==Skills.NAMES.size(),"skill menu opens")
	if not panel: return
	click(panel.switches[0])
	click(panel.switches[2])
	check(Skills.cost(menu.build.skills)==3 and panel.switches[1].disabled,"one plus two slots")
	click(panel.plus)
	check(menu.build.extra_slots==1 and menu.build.remaining()==Progress.MAXIMUM-1 and not panel.switches[1].disabled,"buy slot")
	click(panel.switches[1])
	check(panel.minus.disabled and not menu.build.adjust_slots(-1),"cannot refund occupied slot")
	click(panel.switches[1])
	click(panel.minus)
	check(menu.build.extra_slots==0 and menu.build.remaining()==Progress.MAXIMUM,"refund")
	click(panel.switches[2])
	click(panel.tabs[1])
	var affinity = panel.ids.find(&"affinity")
	check(not panel.rows[0].visible and panel.rows[affinity].visible and not panel.switches[affinity].disabled,"uncommon tab")
	click(panel.switches[affinity])
	check(menu.build.skill(&"affinity")==3 and panel.switches[panel.ids.find(&"current")].disabled,"shared capacity")
	click(panel.switches[affinity])
	click(panel.tabs[2])
	var toes_index = panel.ids.find(&"toes")
	check(panel.rows[toes_index].visible and not panel.rows[affinity].visible,"rare tab")
	click(panel.switches[toes_index])
	check(menu.build.skill(&"toes")==3 and panel.switches[panel.ids.find(&"pyramid")].disabled,"rare capacity")
	click(panel.switches[toes_index])
	click(panel.tabs[0])
	click(panel.switches[2])
	check(panel.rows[0].visible and not panel.rows[affinity].visible,"return to common tab")
	check(panel.summary.visible and not panel.descriptions[0].visible, "skill summary is the default")
	click(panel.compare)
	check(not panel.summary.visible and panel.descriptions[0].visible, "compare exposes rank effects")
	click(panel.descriptions[0])
	check(menu.build.skill(&"eye")==1 and menu.build.progress.skill_level(&"eye")==3,"choose lower effect without losing progress")
	check(not menu.build.choose_rank(&"eye",4) and menu.build.skill(&"eye")==1,"reject locked rank")
	check(menu.build.save() and Build.new().skill(&"eye")==1,"persist reduced rank")
	click(panel.switches[2])
	click(panel.switches[2])
	check(menu.build.skill(&"eye")==1,"retain rank on re-equip")
	click(panel.compare)
	check(panel.summary.visible and panel.summary.text == Skills.rank_effect(&"eye",1), "compact view reflects selected level")
	click(panel.rank_buttons[2])
	menu._close_skills()
	check(menu.build.save(),"save selection")
	var copy := Build.new()
	check(copy.skills=={&"home":3,&"eye":3},"reload selection")
	menu.build.skills = {}
	menu.build.points = Vector3i(0,0,3)
	menu.build.progress.tapes[&"firearms"] = 6
	menu._sync()
	menu._open_skills()
	panel = menu.skill_panel
	var gun: int = panel.ids.find(&"firearms")
	panel._select(gun)
	click(panel.switches[gun])
	check(menu.build.skills.has(&"firearms") and "未生效" in panel.status.text,"firearms: keep equipped under four")
	menu._close_skills()
	check("枪械未生效" in menu.slots.text,"firearms: inactive in spell menu")
	menu._adjust(2,1)
	check(menu.build.spell_capacity()==0 and "弹匣 2 发" in menu.slots.text,"firearms: four slots activate sniper")
	menu._adjust(2,5)
	check("弹匣 4 发" in menu.slots.text,"firearms: nine empty slots")
	click(menu.spell_buttons[2])
	check(menu.build.used_slots()==2 and "弹匣 3 发" in menu.slots.text,"firearms: subtract two spell slots immediately")
	menu._open_skills()
	panel = menu.skill_panel
	panel._select(gun)
	click(panel.rank_buttons[1])
	check("14 发" in panel.status.text and menu.build.magazine_capacity()==14,"firearms: rifle selection matches live capacity")
	menu._close_skills()
	menu._adjust(2,-6)
	check(menu.build.skills.has(&"firearms") and not menu.build.skill(&"firearms") and menu.build.used_slots()==2,"firearms: inactive after refund")
	menu.build.set_skill(&"firearms", false)
	menu.build.progress.tapes[&"charged_burst"] = 6
	var tape := Loot.recording(&"charged_burst", 1)
	check(tape.rarity == Loot.Item.Rarity.RARE and tape.inspect_model != null and Skills.thresholds(&"charged_burst") == [1,3,6], "charged burst: rare recording")
	menu._open_skills()
	panel = menu.skill_panel
	var burst_index: int = panel.ids.find(&"charged_burst")
	panel._select(burst_index)
	click(panel.switches[burst_index])
	menu._close_skills()
	var burst_button: Button = menu.spell_buttons[Build.OPTIONS.find(Build.BURST)]
	check(menu.build.skill(&"charged_burst") == 3 and burst_button.button_pressed and menu.build.used_slots() == 3, "charged burst: required spell costs a slot")
	click(burst_button)
	check(burst_button.button_pressed and Build.BURST in menu.build.loadout, "charged burst: cannot toggle off")
	menu._adjust(2,-2)
	check(menu.build.loadout == [Build.BURST], "charged burst: trim only optional spells")
	menu._adjust(2,-1)
	check(menu.save_button.disabled and not menu.build.can_save(), "charged burst: need a slot to save")
	menu._adjust(2,1)
	menu.build.restore_spells([Build.MUSCLE.id])
	check(menu.build.loadout == [Build.BURST], "charged burst: reserve slot on restore")
	menu.build.set_skill(&"charged_burst",false)
	menu.build.equip(Build.BURST,false)
	check(menu.build.loadout.is_empty(), "charged burst: unlock after removing passive")
	menu.free()
	var build := Build.new()
	var extra := -Skills.BASE_SLOTS
	for id in Skills.COMMON: extra += Skills.COST[id]
	check(build.adjust_slots(extra),"capacity")
	for id in Skills.COMMON:
		if not build.skill(id): check(build.set_skill(id,true),"equip "+str(id))
	build.points=Vector3i(1,1,2)
	build.equip(Build.BLADE,true)
	build.adjust_sensitivity(&"sole",build.sensitivity_remaining())
	check(build.remaining()==Progress.MAXIMUM-extra-4 and build.save(),"save full loadout")

func ever_sight(stage) -> void:
	var p = stage.player
	var survey = stage.perception
	var hud = stage.get_node("Overlay/Location/MagicHUD")
	var events := {"scans": 0, "casts": 0}
	survey.scanned.connect(func(_count): events.scans += 1)
	p.spell_cast.connect(func(_spell, _result, _method): events.casts += 1)
	var tape := Loot.recording(&"ever_sight", 1)
	check(tape.rarity == Loot.Item.Rarity.RARE and tape.inspect_model != null, "ever sight: rare tape")
	check(Skills.thresholds(&"ever_sight") == [1,3,6] and Skills.COST[&"ever_sight"] == 3, "ever sight: progression")
	p.build.skills = {&"ever_sight": 1}
	p.mana = 60
	p.spell_cooldowns.clear()
	p.cast_spell(Build.PERCEPTION)
	p.cancel_cast()
	check(not p.sight_enabled, "ever sight: interrupted chant")
	for rank in [1,2,3]:
		p.build.skills = {&"ever_sight": rank}
		p.spell_cooldowns.clear()
		p.mana = 0 if rank == 3 else 60
		var start: float = p.mana
		var cost: int = p.spell_cost(Build.PERCEPTION)
		check(cost == (0 if rank == 3 else Build.PERCEPTION.mana_cost), "ever sight: activation cost %d" % rank)
		hud.cast.pressed.emit()
		if p.casting: p._advance_cast(10.0)
		hud._process(0.0)
		check(p.sight_enabled and not hud.cast.disabled and p.mana == start - cost, "ever sight: toggle during cooldown")
		var cooldown: float = p.cooldown_left(Build.PERCEPTION)
		var before := events.duplicate()
		survey._process(survey.SIGHT_INTERVAL)
		check(events.scans == before.scans + 1 and events.casts == before.casts, "ever sight: pulse without recasting")
		p._advance_sight(0.5)
		p._advance_sight(2.5)
		check(p.sight_enabled and p.mana == start - cost - [0,6,3,0][rank], "ever sight: game time drain %d" % rank)
		hud.cast.pressed.emit()
		survey._process(survey.SIGHT_INTERVAL)
		check(events.scans == before.scans + 1, "ever sight: no pulse after switch off")
		check(not p.sight_enabled and p.cooldown_left(Build.PERCEPTION) == cooldown, "ever sight: off without recasting")
	p.build.skills = {&"ever_sight":1}
	p._set_sight(true)
	p.mana = 1
	p._advance_sight(1.0)
	check(not p.sight_enabled and p.mana == 0, "ever sight: stop on exhaustion")
	p.mana = 30
	p._set_sight(true)
	p._advance_sight(0.25)
	var saved := State.capture(stage)
	check(Slots._can_restore(saved) and saved.actor.values.sight_enabled and saved.actor.values.sight_clock == 0.25, "ever sight: save fractional drain")
	saved.actor.values.sight_clock = -1.0
	check(not Slots._can_restore(saved), "ever sight: reject invalid time")
	saved.actor.values.erase("sight_clock")
	saved.actor.values.erase("sight_enabled")
	check(Slots._can_restore(saved), "ever sight: accept older saves")

func run() -> void:
	var prefix := "user://skill_test_%d_" % OS.get_process_id()
	Progress.storage_path=prefix+"progress.cfg"
	Build.storage_path=prefix+"talents.cfg"
	starter_profile()
	var blank := ConfigFile.new()
	blank.set_value("escape","credit",0)
	check(blank.save(Progress.storage_path) == OK, "skills: empty progression fixture")
	await skill_page()
	await packed_page()
	await profile()
	legacy_profile()
	await menu_flow()
	change_scene_to_file(Slots.DEBUG_MAP)
	await scene_changed
	await physics_frame
	var stage=current_scene
	var actor=stage.player
	var body=actor.body
	var debug_spells: Array = actor.build.loadout.duplicate()
	actor.build.loadout.clear()
	check(actor.build.adjust_spell_slots(3), "run: purchase spell slots")
	actor.build.equip(Build.DECOY,true)
	var snapshot: Dictionary = stage.RunState.capture(stage)
	check(snapshot.build.extra_spell_slots == 3 and Slots._can_restore(snapshot), "run: valid extra spell slots")
	snapshot.build.extra_spell_slots = 4
	check(not Slots._can_restore(snapshot), "run: reject fourth extra spell slot")
	actor.build.loadout.clear()
	actor.build.adjust_spell_slots(-3)
	actor.build.loadout.assign(debug_spells)
	check(actor.home_rank==3 and actor.strength==7 and actor.dexterity==4 and actor.stamina_limit==165,"starting stats")
	check(actor.mana_storage_capacity==110 and actor.mana_limit==110 and is_equal_approx(actor.base_move_speed(),actor.speed*1.15),"reserve and movement")
	var start:Vector2=actor.position
	var rooms:={}
	for patch in stage.get_node("Floor").patches: rooms[patch.name]=patch.area.get_center()
	actor.position=rooms["档案室"]
	actor.sync_skill_room()
	check(actor.home_rank==0 and actor.strength==4 and actor.dexterity==1 and actor.stamina<=120,"leave room")
	actor.position=rooms["员工休息室"]
	actor.sync_skill_room()
	check(actor.home_rank==3 and actor.stamina==120,"rest room, no free refill")
	actor.position=start
	actor.sync_skill_room()
	for label in NoiseCheck.MOUTHS:
		NoiseCheck.wear_mouth(body,label)
		for level in [1,2,3]:
			actor.build.skills[&"breath"]=level
			var expected: float = [0.25,[0.0,0.125,0.25][level-1],0.0][NoiseCheck.MOUTHS[label][0]]
			check(actor.breathing_bonus()==expected,"breathing rank %d with %s" % [level,label])
	NoiseCheck.wear_mouth(body,"no gag")
	var sheet=stage.get_node("Overlay/Location/BodyInspector")
	sheet.effects._refresh()
	for id in Skills.COMMON:
		var index = sheet.effects.first_skill + sheet.effects.skill_ids.find(id)
		check(sheet.effects.buttons[index].visible,"buff icon "+str(id))
	var saved_skills: Dictionary = actor.build.skills
	actor.build.skills = {&"luck":1, &"eye":2}
	sheet.effects._refresh()
	for i in Skills.NAMES.size():
		var id = Skills.NAMES.keys()[i]
		check(sheet.effects.buttons[sheet.effects.first_skill+i].visible == actor.build.skills.has(id),"sparse skill order "+str(id))
	var hud_magic = stage.get_node("Overlay/Location/MagicHUD")
	var wave_icon: int = sheet.effects.first_skill + sheet.effects.skill_ids.find(&"wave")
	for rank in 4:
		actor.build.skills = {&"wave":3, &"lucid":rank, &"blade":rank}
		sheet.effects._refresh()
		sheet.effects._hover(wave_icon,true)
		var duration: String = ["1.5 秒","1.35 秒","1.2 秒","1.05 秒"][rank]
		check(duration in sheet.effects.caption.text and "强化消耗 10 魔力" in sheet.effects.caption.text,"wave: live cooldown and cost at lucid rank %d" % rank)
		sheet.effects._hover(wave_icon,false)
		var blade_hint: String = hud_magic._effect(Build.BLADE)
		check(("切割 %d 次" % actor.blade_limit()) in blade_hint and ("不占道具栏" in blade_hint) == (rank == 3),"blade: concise charge count and direct mode %d" % rank)
	actor.build.skills = saved_skills
	sheet.effects._refresh()
	var survey=stage.perception
	var site=stage.crevices[0]
	var saved_pos:Vector2=site.global_position
	site.global_position=actor.global_position+Vector2(45,0)
	survey.known.erase(site)
	actor.build.skills[&"eye"]=1
	check(not survey._can_discover(site,true,null),"eye one excludes distant crack")
	actor.build.skills[&"eye"]=2
	check(survey._can_discover(site,true,null),"eye two discovers in-sight crack")
	site.global_position=saved_pos
	actor.build.skills[&"eye"]=3
	survey.on_spell_cast(actor.PERCEPTION,Spell.Result.FAILED,Spell.Method.HANDS)
	check(survey.directions.targets.is_empty(),"failed perception")
	survey.on_spell_cast(actor.PERCEPTION,Spell.Result.SUCCESS,Spell.Method.HANDS)
	check(survey.directions.targets.has(0) and survey.directions.targets.has(2),"spring and safe")
	for i in survey.directions.targets:
		check(not survey.known.has(survey.directions.targets[i]),"direction does not discover")
	var spring=survey.directions.targets.get(0)
	if spring:
		survey.observe(spring)
		survey.directions.update(stage)
		check(not survey.directions.targets.has(0),"remove discovered target")
	for i in 4:
		actor.build.skills[&"blade"]=i
		check(actor.blade_limit()==[2,3,4,4][i],"blade limits")
	var drops=stage.get_node("GroundItems").get_child_count()
	var point:=&"ankle"
	body.set_sample_worn(point,true,State.Binding.Kind.BELT)
	sheet._select(point)
	var source=actor.escape.BLADE_SOURCE
	check(not sheet.tool_buttons[source].visible,"no charges before cast")
	actor.spell_rng.seed=1
	actor.mana = 59
	check(actor.cast_spell(Build.BLADE)==actor.Spell.Result.NO_MANA and actor.mana==59,"direct blade needs 60")
	actor.mana = 60
	actor.cast_spell(Build.BLADE)
	check(actor.mana==0,"direct blade pays double")
	actor._advance_cast(50.0)
	check(actor.direct_blade() and actor.magic_knife.remaining_uses==4 and drops==stage.get_node("GroundItems").get_child_count(),"direct charges")
	check(actor.escape.tool_at(point,source)==actor.magic_knife,"cut available")
	var button:Button=sheet.tool_buttons[source]
	check(button.visible and button.get_meta(&"tool").remaining_uses == 4 and button.accessibility_description.contains("魔力刃"),"direct blade action in detail")
	button.pressed.emit()
	if actor.escape.target: actor.escape.advance(50.0)
	check(actor.magic_knife.remaining_uses==3,"use one charge")
	var data:=State.capture(stage)
	var bad:=data.duplicate(true)
	bad.build.skills[&"home"]=4
	check(not Slots._can_restore(bad),"invalid rank")
	check(Slots.load_run(self,bytes_to_var(var_to_bytes(data))),"run save")
	await scene_changed
	await physics_frame
	stage=current_scene
	actor=stage.player
	check(actor.build.skills.size()==Skills.COMMON.size() and actor.build.skill(&"plumber")==3 and actor.build.skill(&"bolt_mastery")==3 and actor.home_rank==3 and actor.magic_knife.remaining_uses==3,"restore skills and uses")
	check(stage.perception.directions.targets.has(2),"restore direction")
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	await physics_frame
	stage=current_scene
	actor=stage.player
	survey=stage.perception
	var units=stage.get_node("PatrolEncounter").units
	check(not units.is_empty(),"normal mode patrols")
	if not units.is_empty():
		var unit=units[0]
		unit.position=actor.position+Vector2(10,0)
		unit.show()
		unit.cargo.append(Loot.tool(0))
		actor.build.skills[&"eye"]=2
		unit.sensed_cargo=0
		survey._process(0)
		check(unit.sensed_cargo==0,"eye rank two excludes cargo")
		actor.build.skills[&"eye"]=3
		survey._process(0)
		check(unit.sensed_cargo==unit.cargo.size(),"visible enemy cargo")
		for rank in [1,2,3]:
			actor.build.skills[&"sense"]=rank
			survey.on_spell_cast(actor.PERCEPTION,Spell.Result.SUCCESS,Spell.Method.HANDS)
			check(survey.directions.targets.size()==rank,"direction count at "+str(rank))
		var enemy=survey.directions.targets.get(1)
		if enemy:
			for candidate in units:
				if candidate.health>0 and not survey.sight.can_see(candidate.global_position,false,true):
					check(actor.position.distance_to(enemy.position)<=actor.position.distance_to(candidate.position),"nearest enemy")
			survey.directions.update(stage)
			check(not survey.directions.update(stage),"stationary directions reuse drawing")
			var original_position: Vector2 = enemy.global_position
			enemy.global_position += Vector2.RIGHT
			check(survey.directions.update(stage),"moving target refreshes directions")
			enemy.global_position = original_position
			stage.run_seconds+=9.99
			survey.directions.update(stage)
			check(survey.directions.targets.has(1),"tracking before timeout")
			stage.run_seconds+=0.02
			check(survey.directions.update(stage),"expired target refreshes directions")
			check(not survey.directions.targets.has(1),"tracking timeout")
	change_scene_to_file(ProjectSettings.get_setting_with_override("application/run/play_scene"))
	await scene_changed
	ever_sight(current_scene)
	unload_current_scene()
	await process_frame
	await legacy_run()
	unload_current_scene()
	await create_timer(0.5).timeout
	for path in [Build.storage_path,Progress.storage_path]: DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("SKILLS ",checks," checks ",errors," errors")
	quit(int(errors>0))
