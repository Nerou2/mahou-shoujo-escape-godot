extends "res://tools/verify_touch.gd"

const Catalog := preload("res://items/catalog.gd")
const Book := preload("res://factory/field_guide.gd")
const Security := Guide.SecurityGuide
var book: Book

func settle() -> void:
	for frame in 5: await process_frame

func capture(name: String) -> void:
	if OS.get_cmdline_user_args().is_empty() or DisplayServer.get_name()=="headless": return
	for frame in 16: await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join(name+".png"))==OK,"guide screenshot")

func query(words: String) -> void:
	book.search.text = words
	book.search.text_changed.emit(words)

func displayed_fact(label: String) -> String:
	for row in book.stats.get_children():
		if row is HBoxContainer and row.get_child(0).text==label:
			return row.get_child(1).text
	return ""

func check_original_pages() -> void:
	var gear := Guide.entries(Guide.Page.BINDINGS)
	var ratings := preload("res://factory/equipment_ratings.gd").new()
	for entry in gear:
		for item in entry.variants:
			ratings.present(item)
			check(ratings.visible and ratings.rows.values().all(func(n):return n>=-1 and n<=5), "guide ratings: "+entry.title)
			if item.kind == Guide.Kind.INSERT_WAND:
				check(ratings.rows == {"电池容量":5,"震动快感":3,"牵扯快感":2},"pearl ratings")
			elif item.kind == Guide.Kind.CLASSIC_INSERT:
				check(ratings.rows == {"电池容量":5,"震动快感":2,"牵扯快感":3},"classic ratings")
			elif item.kind == Guide.Kind.HANDCUFFS:
				check(ratings.rows["挣扎难度"] == -1, "no struggle rating for cuffs")
	ratings.present(null)
	check(not ratings.visible and ratings.rows.is_empty(), "clear ratings with selection")
	ratings.free()
	var kinds := {}
	for entry in gear:
		for binding in entry.variants:
			kinds[binding.kind] = true
			var facts := Guide.binding_facts(binding)
			check(not facts["解除方式"].is_empty(), "guide removal: "+entry.title)
			if binding.motor:
				check(facts["电量上限"]==str(int(binding.motor.capacity)), "guide battery: "+entry.title)
			if binding.kind==Guide.Kind.WAND:
				check(not facts["解除方式"].contains("解开"), "guide mounted wand cannot be unfastened directly")
			if binding.trait_of("zipper"):
				check("拉链" in facts["解除方式"], "guide zipper: "+entry.title)
	for kind in Guide.Kind.values():
		check(kinds.has(kind), "guide missing binding: "+str(kind))
	for entry in Guide.entries(Guide.Page.ITEMS):
		var item = entry.item
		if item.supply_id in Catalog.ids("tool"):
			check(entry.facts["使用次数"]=="%d 次"%item.maximum_uses, "guide tool uses: "+entry.title)
			if item.effect_fraction>0:
				check(entry.facts["基础效果"]=="%d%%"%roundi(item.effect_fraction*100), "guide tool effect: "+entry.title)
	var spells := [Guide.Actor.PERCEPTION,Guide.Actor.UNLOCK,Guide.Actor.BOLT]+Guide.Build.OPTIONS
	var rows := Guide.entries(Guide.Page.SPELLS)
	for spell in spells:
		var index := rows.find_custom(func(e):return e.title==spell.resource_name)
		check(index>=0,"guide spell: "+spell.resource_name)
		if index<0: continue
		var stats: Dictionary = rows[index].facts
		var cooldown := str(spell.cooldown)+" 秒"
		if spell == Guide.Actor.Talents.INVISIBLE: cooldown = "现身后 "+cooldown
		if spell == Guide.Actor.Talents.CALM: cooldown = "效果结束后 "+cooldown
		check(stats["魔力消耗"]=="%s 点"%Guide.Actor.Spell.number_text(spell.mana_cost) and stats["施法部位"]==spell.required_parts_text()
			and stats["冷却"]==cooldown and stats["法术栏"]==("%d 栏"%spell.slot_cost if spell.slot_cost else "不占用"),"guide spell facts: "+spell.resource_name)
	check(Guide.entries(Guide.Page.TRAITS).size()==Guide.Build.TRAITS.size(),"guide trait coverage")
	check(Guide.entries(Guide.Page.EFFECTS).size()==Guide.Status.NAMES.size(),"guide effect coverage")
	for touch in [false,true]:
		var help := str(Guide.entries(Guide.Page.HELP,touch))
		check("危险值 +40" in help and not "掉率翻倍" in help and "下次多用 3 分钟" in help, "guide difficulty and repeat repair")
		check("9%、15%、20%" in help and "19%、25%、30%" in help, "guide base supply odds")
		check("100 点满档" in help and "28%、40%、50%" in help and "罕见率均为 40%" in help, "guide max supply odds")
		check("普通和罕见各降低 2.5 个百分点" in help and "满档仍生效" in help, "guide independent luck bonus")

func check_iron_skin() -> void:
	const Art := Security.Iron.IronArt
	var original := Art.Options.settings_path
	var path := "user://test_iron_guide_%d.cfg" % OS.get_process_id()
	Art.Options.settings_path = path
	var actor := Art.new()
	check(actor.portrait.atlas == Art.Atlas, "Iron defaults to the original sprite")
	query("铁男")
	await settle()
	check(not book.active.has("iron_skin") and book.studio.visible, "Iron guide keeps the model")
	for button in book.stats.get_parent().find_children("*","Button",true,false):
		check(button.text not in ["故障机器人","原版"],"Iron customization moved to wardrobe")
	Art.Options.settings_path = original
	if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	query("")

func run() -> void:
	book = Book.new()
	book.preview_alert = 69
	root.add_child(book)
	await settle()
	check(book.tabs.size()==Guide.Page.size(),"guide tabs")
	for tab in book.tabs:
		check(tab.get_global_rect().end.x <= book.back.global_position.x,"guide navigation width")
	check_original_pages()
	for kind in Guide.Binding.Kind.values().filter(func(k): return Guide.Binding.Traits.of(k, "sleeve") > 0) + [Guide.Kind.REINFORCEMENT_BELT,Guide.Kind.SHOULDER_STRAP,
			Guide.Kind.VIBRATION_EGG,Guide.Kind.VIBRATION_RING,Guide.Kind.BLINDFOLD,Guide.Kind.HIGH_HEELS]:
		var row := book.results.find_custom(func(e):return e.variants[0].kind==kind)
		book._select(row)
		await settle()
		check(book.grades.size()==3,"guide grade choices "+book.active.title)
		for i in book.grades.size():
			tap(book.grades[i])
			await settle()
			check(displayed_fact("等级")=="%d 级"%(i+2),"guide grade selection "+book.active.title)
			if kind in [Guide.Kind.VIBRATION_EGG,Guide.Kind.VIBRATION_RING]:
				var motor := Guide.Binding.Motor.new(i+2)
				check(displayed_fact("电量上限")==str(int(motor.capacity)),"guide grade battery changes")
				check(book.stats.get_child(-1).rows["电池容量"] == [2,2,3][i],"selected grade changes capacity rating")
	for page in [Guide.Page.ENEMIES,Guide.Page.TRAPS,Guide.Page.SKILLS]:
		tap(book.tabs[page])
		await settle()
		check(book.page==page,"guide tab via touch")
		var expected: int = {Guide.Page.ENEMIES:6,Guide.Page.TRAPS:Security.Kind.size()+7,Guide.Page.SKILLS:Guide.Skills.NAMES.size()}[page]
		check(book.results.size()==expected,"guide entry count "+str(page))
		var titles := {}
		for i in book.results.size():
			book._select(i)
			await settle()
			var entry := book.active
			check(not titles.has(entry.title) and entry.icon != null and not entry.sections.is_empty(),"guide article "+entry.title)
			titles[entry.title] = true
			check(book.reader.size.x<=book.scroll.size.x+1,"guide horizontal fit "+entry.title)
			if entry.has("model"):
				check(book.studio.model!=null,"guide display model "+entry.title)
				check(entry.icon.get_width()==entry.icon.get_height(),"guide single-frame thumbnail "+entry.title)
			if entry.has("bands"):
				var buttons := book.reader.find_children("*","Button",true,false).filter(func(b):return b.accessibility_name.begins_with("警戒 "))
				check(buttons.size()==entry.bands.size(),"alert options "+entry.title)
				if entry.group in ["巡逻单位","精英巡卫"]:
					check(entry.facts.has("脱战恢复"), "guide patrol recovery: "+entry.title)
					var unit := Security.Patrol.new()
					unit.kind = Security.Patrol.Kind.DRONE if entry.title.ends_with("无人机") else Security.Patrol.Kind.BOX
					unit.base_health = Security.Patrol.DRONE_HEALTH if unit.kind==Security.Patrol.Kind.DRONE else Security.Patrol.BOX_HEALTH
					# Off-tree units do not run Patrol._ready, which normally parents the beam.
					unit.add_child(unit._beam)
					if entry.group=="精英巡卫": unit.make_elite(2)
					for points in Security.BANDS:
						unit.apply_alert(Security.Alert.tier_for(points))
						check(entry.bands.has(points) and entry.bands[points]["生命"]==str(unit.max_health),"guide health at %d: %s" % [points,entry.title])
					unit.free()
				if entry.title=="警报陷阱" and not buttons.is_empty():
					check(buttons[2].button_pressed,"guide 69 uses medium tier")
					tap(buttons.back())
					await settle()
					check(book.preview_alert==70 and displayed_fact("警戒变化")=="+14","guide high alert alarm")
					tap(buttons.front())
					await settle()
					check(book.preview_alert==0 and displayed_fact("警戒变化")=="+6","guide reset alert")
			if entry.title in ["无人机","铁男","拘束具炮台","地板压板","红外线","波动拳"]:
				await capture(entry.title)
		if page==Guide.Page.ENEMIES:
			query("密码卡 档案室")
			check(book.results.size()==1 and book.active.title=="精英拘束盒","guide card search")
			query("飞行物")
			check(book.results.size()==1 and book.active.title=="铁男","guide projectile search")
			await check_iron_skin()
			query("")
		if page==Guide.Page.TRAPS:
			for title in Security.FloorTraps.NAMES: check(titles.has(title),"plate effect "+title)
			query("自动复位")
			check(book.active.title=="陷阱强化","guide trap modifiers")
			query("拆除 绊线")
			check(not book.results.is_empty() and book.active.title=="绊线","guide wire search")
		if page==Guide.Page.SKILLS:
			for id in Guide.Skills.NAMES: check(titles.has(Guide.Skills.NAMES[id]),"guide skill "+id)
	print("FIELD GUIDE ",checks," checks ",errors," errors")
	book.queue_free()
	await settle()
	quit(int(errors>0))
