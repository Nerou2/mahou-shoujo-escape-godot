extends "res://tools/verify_skills.gd"

func run() -> void:
	var prefix := "user://talent_slots_%d_"%OS.get_process_id()
	Build.storage_path = prefix+"talents.cfg"
	Progress.storage_path = prefix+"progress.cfg"
	Progress.active_slot = 1
	var menu := Menu.new()
	root.add_child(menu)
	await process_frame
	var initial := menu.build.snapshot()
	var owner := menu.build.progress
	var original := menu.build.preset_path()
	var broken := initial.duplicate(true)
	broken[3] = false
	check(menu.build.preset_draft(broken)==null,"talents: malformed slot rejected")
	broken = initial.duplicate(true)
	broken.spells.append("res://unknown.tres")
	check(menu.build.preset_draft(broken)==null,"talents: no silent spell loss")
	tap(menu.preset_button)
	await process_frame
	var rows := menu.preset_list.preset_rows
	check(rows.size()==3 and rows.all(func(row): return row.apply.disabled),"talents: three blank slots")
	click(rows[0].save)
	check(rows[0].save.disabled and not rows[0].apply.disabled,"talents: saved marker")
	tap(rows[0].rename)
	rows[0].field.text = "  常用  "
	click(rows[0].save)
	menu_key(KEY_ESCAPE)
	check(menu.skill_panel!=null and menu.preset_panel==null,"talents: back to passive skills")
	click(menu.allocation_button)
	var draft := menu.build
	draft.points = Vector3i(5,5,8)
	draft.exchange(1)
	draft.adjust_slots(1)
	draft.adjust_spell_slots(1)
	draft.choose_rank(&"home",1)
	draft.equip(Build.MUSCLE,false)
	draft.equip(Build.MUSCLE,true)
	draft.sensitivity.clear()
	draft.adjust_sensitivity(&"sole",5)
	menu._sync()
	click(menu.preset_button)
	rows = menu.preset_list.preset_rows
	check(rows[0].title.text=="常用" and rows[1].save.disabled and not rows[0].apply.disabled,"talents: incomplete draft can still load")
	click(menu.allocation_button)
	draft.adjust_sensitivity(&"anus",draft.sensitivity_remaining())
	menu._sync()
	var custom := draft.snapshot()
	check(custom!=initial and draft.can_save() and draft.chosen_rank(&"home")==1,"talents: valid custom build")
	click(menu.preset_button)
	rows = menu.preset_list.preset_rows
	click(rows[1].save)
	check(rows[1].names.tooltip_text.contains(Skills.NAMES[&"home"]) and rows[1].names.tooltip_text.contains(Build.MUSCLE.resource_name),"talents: icon descriptions")
	click(rows[0].save)
	check(rows[0].save.text=="确认覆盖","talents: overwrite confirmation")
	menu_key(KEY_ESCAPE)
	tap(rows[0].apply)
	check(menu.build.snapshot()==initial and menu.allocation.visible and menu.numbers[0].text=="10","talents: load original with UI refresh")
	click(menu.preset_button)
	rows = menu.preset_list.preset_rows
	click(rows[1].apply)
	check(menu.build.snapshot()==custom and menu.build.progress==owner and menu.build.skill(&"home")==1,"talents: order, rank, slots, sensitivity and profile retained")
	check(Build.new().snapshot()==initial,"talents: applying a preset does not commit")
	click(menu.skill_button)
	check(menu.skill_panel.build==menu.build and menu.skill_panel.levels.size()>0,"talents: passive editor sees new draft")
	click(menu.preset_button)
	rows = menu.preset_list.preset_rows
	click(rows[0].save)
	click(rows[0].save)
	check(rows[0].title.text=="常用" and rows[0].save.disabled,"talents: overwrite keeps title")
	click(rows[0].remove)
	menu_key(KEY_ESCAPE)
	check(not rows[0].apply.disabled,"talents: cancel delete")
	click(rows[0].remove)
	click(rows[0].save)
	check(rows[0].apply.disabled and not rows[1].apply.disabled,"talents: delete only one slot")
	menu_key(KEY_ESCAPE)
	menu_key(KEY_ESCAPE)
	await process_frame
	check(Build.new().snapshot()==initial,"talents: cancel leaves active build intact")
	Progress.active_slot = 0
	menu = Menu.new()
	root.add_child(menu)
	await process_frame
	click(menu.preset_button)
	check(menu.preset_list.presets.entries.is_empty() and menu.build.preset_path()!=original,"talents: personal slots independent")
	check(menu.build.preset_draft(custom)==null,"talents: reject unavailable skills or overspent build")
	var personal := menu.build.snapshot()
	click(menu.preset_list.preset_rows[1].save)
	check(menu.preset_list.presets.entries.slot2==personal,"talents: saving a personal slot at the same index")
	# 0.04 marked the muscle spell with a flag instead of the id list.
	var profile := ConfigFile.new()
	profile.set_value("build","points",Vector3i(0,0,10))
	profile.set_value("build","muscle",true)
	check(profile.save(Progress.profile_path(Build.storage_path,false))==OK,"talents: write a 0.04 profile")
	var old_profile := Build.new(false)
	check(old_profile.loadout.map(func(spell): return spell.id)==[Build.MUSCLE.id],"talents: 0.04 muscle flag loads the muscle spell")
	# A damaged spell list is ignored, not iterated over or guessed at.
	for bad in [null,{"muscle_spell": true},7,"muscle_spell"]:
		profile = ConfigFile.new()
		profile.set_value("build","points",Vector3i(0,0,10))
		profile.set_value("build","spells",bad)
		check(profile.save(Progress.profile_path(Build.storage_path,false))==OK,"talents: write a damaged profile")
		var damaged := Build.new(false)
		check(damaged!=null and damaged.loadout.is_empty(),"talents: damaged spell list %s ignored"%[bad])
	menu.queue_free()
	await process_frame
	Progress.active_slot = 1
	menu = Menu.new()
	menu.launch_after_save = true
	root.add_child(menu)
	await process_frame
	click(menu.preset_button)
	click(menu.preset_list.preset_rows[1].apply)
	click(menu.save_button)
	check(menu.is_queued_for_deletion() and Build.new().snapshot()==custom,"talents: next commits loaded build")
	# Version 0.04 wrote file paths into preset slots. Those slots must still load and count as saved.
	var shipped: Dictionary = custom.duplicate(true)
	shipped.spells = shipped.spells.map(func(id): return "res://player/%s.tres" % id)
	var cfg := ConfigFile.new()
	cfg.set_value("talents","slot1",shipped)
	check(cfg.save(original)==OK,"talents: write a 0.04 slot")
	menu = Menu.new()
	root.add_child(menu)
	await process_frame
	click(menu.preset_button)
	rows = menu.preset_list.preset_rows
	check(not rows[0].apply.disabled and rows[0].save.disabled and rows[0].save.text=="已保存","talents: 0.04 slot usable and marked as saved")
	var read = menu.build.preset_draft(shipped)
	check(read!=null and read.snapshot()==custom,"talents: 0.04 slot keeps the same choices")
	tap(rows[0].rename)
	rows[0].field.text = "旧"
	click(rows[0].save)
	check(cfg.load(original)==OK and cfg.get_value("talents","slot1",{}).get("spells")==shipped.spells,"talents: rewritten slot stays readable by 0.04")
	menu.build.equip(Build.MUSCLE,false)
	click(rows[0].apply)
	check(menu.build.snapshot()==custom,"talents: 0.04 slot applied")
	menu.queue_free()
	await process_frame
	for file in [original,Progress.profile_path(Build.storage_path),Build.new(false).preset_path()]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	print("TALENT PRESETS ",checks," checks ",errors," errors")
	quit(1 if errors else 0)
