extends RefCounted

# Save the original row format. Translate only for display in either view.
func render(words: String) -> String:
	var translated := tr(words)
	if translated != words or words.is_empty(): return translated
	if words.begins_with("进度　"): return tr("进度　") + words.trim_prefix("进度　")
	if words.begins_with("耐久　"): return tr("耐久") + "　" + words.trim_prefix("耐久　")
	if words.contains("映片 +"):
		var pieces := words.rsplit("映片 +",true,1)
		for rarity in ["普通","罕见","稀有"]:
			if pieces[0].ends_with(rarity):
				var prefix := render(pieces[0].trim_suffix(rarity).strip_edges())
				var reels := (tr(" %s映片 +%d") % [tr(rarity),pieces[1].to_int()]).strip_edges()
				return reels if prefix.is_empty() else prefix + " · " + reels
	if words.begins_with("升至") and words.ends_with("级"): return (tr(" 升至%d级") % words.to_int()).strip_edges().trim_prefix("· ").trim_prefix("・")
	if words.begins_with("+") and words.ends_with(" 魔法币"): return tr("+%d 魔法币") % words.to_int()
	if words.begins_with("加成后 ") and words.ends_with(" 分"):
		return tr("加成后 %s 分") % words.trim_prefix("加成后 ").trim_suffix(" 分")
	if words.contains(" 件拘束具　") and words.ends_with(" 分"):
		var parts := words.trim_suffix(" 分").split(" 件拘束具　",true,1)
		return tr("%d 件拘束具　%s 分") % [parts[0].to_int(),parts[1]]
	if words.contains(" · "):
		var parts := words.split(" · ")
		for i in parts.size(): parts[i] = render(parts[i])
		return " · ".join(parts)
	if words.ends_with("级") and words.contains("　"):
		var parts := words.rsplit("　",true,1)
		if parts[1].trim_suffix("级").is_valid_int(): return tr(parts[0]) + tr("　%d级") % parts[1].to_int()
	if words.contains(" ×") and words.contains("　"):
		var parts := words.split("　")
		for i in parts.size():
			var pair := parts[i].split(" ×",true,1)
			if pair.size() != 2: continue
			if pair[0] == "上锁": parts[i] = tr("　上锁 ×").trim_prefix("　") + pair[1]
			elif pair[0] == "类型": parts[i] = (tr("　类型 ×%s") % pair[1]).trim_prefix("　")
			else: parts[i] = tr(pair[0]) + " ×" + pair[1]
		words = "　".join(parts)
	if words.begins_with("警戒 "): return tr("警戒") + words.trim_prefix("警戒")
	return words
