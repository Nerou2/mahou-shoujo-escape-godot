extends RefCounted

const Mode := preload("res://modpanel/availability.gd")
const Fixture := preload("res://search_fixture.gd")
const Vent := preload("res://factory/wall_vent.gd")

static func discover_all(stage) -> int:
	if not Mode.allows_tools() or not is_instance_valid(stage) or not stage.is_inside_tree() or stage.is_queued_for_deletion(): return 0
	if stage != stage.get_tree().current_scene or not stage.has_method("describe_fixture"): return 0
	var survey = stage.perception
	var count := 0
	# 遵循原生感知的场景树顺序。箱柜只登记柜体，跳过子门和内部物品。
	for subject in stage.get_tree().get_nodes_in_group(&"survey_fixtures"):
		if not is_instance_valid(subject) or subject.is_queued_for_deletion() or not stage.is_ancestor_of(subject): continue
		if not subject is Node2D or subject.get_parent() is Fixture or not subject.has_method("survey_bounds"): continue
		var bounds: Rect2 = subject.survey_bounds()
		if not bounds.is_finite() or not bounds.has_area(): continue
		var info: Array = stage.describe_fixture(subject, false)
		if info.size() < 2 or str(info[0]).strip_edges().is_empty(): continue
		# 原版单人床以图标和床角高度说明用途，正文为空。
		if subject != stage.bed and str(info[1]).strip_edges().is_empty(): continue
		# 旧档可能只有 known，还需补齐感知列表的索引和持久化顺序。
		survey.sensed[subject] = true
		survey._record_visible(subject, bounds, info[0], survey.fixture_summary(info), null, null, subject.is_in_group(&"survey_secrets"))
		if not subject is Vent: count += 1
	return count
