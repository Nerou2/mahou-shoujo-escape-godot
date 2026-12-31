extends Node2D

const Feedback := preload("res://pixel_top/hook_fx.gd")
const Icon := preload("res://pixel_top/thin_hook.svg")
const Options := preload("res://factory/display_options.gd")
const Overhead := preload("res://pixel_top/foundry/thin-hook.png")
const Height := preload("res://items/item.gd").Height
const Rooms := preload("res://factory/rooms.gd")
static var ROOMS := Rooms.with("wall_hook")
const Binding := preload("res://player/restraint.gd")
# At a low hook, pointing the feet at the fixture selects the raised-leg view.
# Turning the other way still allows shoulder assistance.
const Plus = Binding.K9Plus
const SLOTS := Binding.HOOK_PULL_SITES + [Binding.SUIT_FRONT, Binding.SUIT_BACK] + Binding.HOOK_ASSISTS
const ART_RECT := Rect2(-5.5, -3, 11, 11)
const RELEASE_SLOT := 1
const BEAD_LENGTH := 18.0
const CORE_LENGTH := 2.0
signal broken
const MAGNETIC := 3
const CAPACITY := [80,130,200,2]
const FINISH := ["生锈挂钩","普通挂钩","加固挂钩","磁力钩"]
const METAL := [Color("#db936b"),Color("#b6cbe3"),Color("#87dbce"),Color("#ffc4df")]
var unlimited := false
var quality := 1
var remaining := float(CAPACITY[quality])

func configure_quality(roll: int) -> void:
	quality = 1 if mount_height == Height.LOW else (0 if roll < 25 else (1 if roll < 80 else 2))
	remaining = CAPACITY[quality]

func hook_title() -> String:
	return tr(FINISH[quality])

func wear_label() -> String:
	return "∞" if unlimited else "%d / %d" % [ceili(remaining), CAPACITY[quality]]

func condition() -> String:
	return "%s · %s" % [hook_title(), wear_label()]

func wear_color() -> Color:
	var ratio: float = remaining / CAPACITY[quality]
	return Color("#ff8679") if ratio <= 0.25 else (Color("#ffd086") if ratio <= 0.5 else METAL[quality])

func spend(actor, cost: float, falling := false, unzip := false) -> bool:
	if unlimited or cost <= 0.0 or remaining <= 0.0: return false
	if quality == MAGNETIC:
		if falling: return false
		remaining = 0.0 if unzip else remaining - 1.0
		queue_redraw()
		if remaining <= 0:
			release()
			actor.action_reported.emit("磁力钩脱落", &"info")
			broken.emit()
		return false
	remaining = maxf(0.0, snappedf(remaining - cost, 0.0000001))
	queue_redraw()
	if remaining > 0.0: return false
	release()
	broken.emit()
	_show_feedback(Feedback.Cue.SNAP, actor.global_position)
	actor.action_reported.emit("挂钩断了", &"info")
	if not falling:
		if actor.posture == actor.Posture.STANDING:
			actor._lose_balance(true)
		else:
			actor.emit_noise(actor.NoiseCue.HOOK_BREAK,actor.global_position)
	return true

var bead_start := 0.0
const PULL_DISTANCE := 3.0
const FORCE_STRENGTH := 10
const FORCE_SPEED := 1.5
const SIDE_SPEED := 15.0
var pull_origin := Vector2.ZERO
var initial_height := 0
var inward := Vector2.DOWN
var mount_height := Height.HIGH
var _actor
var _slot: StringName
var _attached
var _feedback: Feedback

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_to_group(&"survey_fixtures")
	set_physics_process(false)

func _draw() -> void:
	if remaining <= 0.0:
		draw_rect(Rect2(-4,-2,8,3),Color("#373e4f"))
		draw_line(Vector2(-1,-1),Vector2(1,1),Color("#aaa4a1"),1.4)
		return
	if remaining <= CAPACITY[quality] * 0.5:
		draw_set_transform(Vector2.ZERO,0.28 if remaining > CAPACITY[quality]*0.25 else 0.55)
	draw_texture_rect(Overhead if Options.foundry else Icon, ART_RECT, false, METAL[quality])
	draw_rect(Rect2(-3,-2,6,1),wear_color())

func survey_bounds() -> Rect2:
	return global_transform * ART_RECT

func interaction_point() -> Vector2:
	return global_position + inward * 4.0

func can_use(actor) -> bool:
	return first_available(actor) != &""

func attached_to(actor) -> bool:
	return _attached != null and _actor == actor and actor.body.effective_binding_at(_slot) == _attached \
		and (actor.zipper_hook == self or _attached.assist_hook == self)

func _busy(actor) -> bool:
	return actor.escape.target != null or actor.in_jump() or actor.step.active or actor.grip_owner() != null

func can_release(actor) -> bool:
	return attached_to(actor) and not _busy(actor)

func first_available(actor) -> StringName:
	var paw := Plus.candidate(self,actor)
	if paw: return paw
	if remaining <= 0.0 or _attached or actor.zipper_hook or _busy(actor):
		return &""
	for slot: StringName in SLOTS:
		if available(actor, slot): return slot
	return &""

func direct_latch(actor, slot: StringName) -> bool:
	return slot == Binding.BEADS and not actor.body.binding_at(slot).trait_of("pull_ring")

func interaction_label(actor, _index: int) -> String:
	var paw := Plus.candidate(self,actor)
	if paw: return "卸下前爪套 Plus" if paw == Plus.FRONT else "卸下后爪套 Plus"
	if attached_to(actor): return "脱钩"
	return "挂上肛钩" if direct_latch(actor,first_available(actor)) else "使用挂钩"

func latch_hint() -> String:
	if _slot in Binding.HOOK_PULL_SITES:
		return tr("已勾住%s，往外拉") % tr(_attached.display_name)
	return tr("拉链已勾住 · 低位") if mount_height == Height.LOW else tr("拉链已勾住")

func contacts(actor, part: StringName) -> bool:
	if (actor.global_position - global_position).dot(inward) < 0.0:
		return false
	return actor.environment_contact(part, interaction_point(), mount_height)

func in_contact_range(actor) -> bool:
	if remaining <= 0.0 or (actor.global_position - global_position).dot(inward) < 0.0:
		return false
	return actor.global_position.distance_squared_to(interaction_point()) <= actor.Footprint.CONTACT_REACH ** 2

func reaches(actor, slot: StringName, allow_alignment := false) -> bool:
	var item = actor.body.effective_binding_at(slot)
	if Plus.is_plus(item): return Plus.can_finish(self,actor,slot)
	if not in_contact_range(actor): return false
	if not item or actor.body.covered_for_tools(slot):
		return false
	var point := interaction_point()
	if slot == Binding.BEADS:
		# Pull travel extends a live tether, never the reach for catching the ring again.
		var previous: Vector3 = item.bead_return
		if previous.z >= 0.0 and point.is_equal_approx(Vector2(previous.x,previous.y)):
			if actor.global_position.distance_to(point) > previous.z + actor.safe_margin: return false
		# The loose end can reach a wall hook above the attachment point.
		var height := Height.MEDIUM if mount_height == Height.HIGH else mount_height
		return actor._profile_contacts(&"anus",point,height,false)
	if slot in Binding.FOOT_HOOKS and actor.posture != actor.Posture.SUPINE: return false
	if slot in Binding.FACE_HOOKS:
		if not actor.body.face_hook_exposed(slot) or actor.posture == actor.Posture.SUPINE: return false
		if actor.marker.to_local(point).y >= 0.0: return false
	if slot in Binding.ARM_HOOKS:
		if actor.posture == actor.Posture.SUPINE or actor.body.cuffed_wrist(item): return false
		if actor.marker.to_local(point).y < 0.0: return false
	if slot in Binding.LEG_HOOKS:
		if actor.posture not in [actor.Posture.STANDING, actor.Posture.CROUCHING, actor.Posture.SITTING]: return false
		if actor.marker.to_local(point).y > 0.0: return false
	if item.kind == Binding.Kind.REINFORCEMENT_BELT or item.trait_of("prayer_sleeve"):
		if actor.posture not in [actor.Posture.STANDING, actor.Posture.CROUCHING]: return false
		if actor.marker.to_local(point).y < 0.0: return false
	if slot in actor.body.SHOULDERS:
		# Both faces of the shoulder can catch a hook, including while seated.
		# The trial can slide either shoulder into place even if only one remains.
		if not (actor._contact_heights(slot) & mount_height): return false
		var side: float = actor.marker.to_local(point).x
		return allow_alignment or absf(side) <= 0.00001 or (side < 0) == (slot == &"shoulder_left")
	# A standing latch has no higher posture to pull from.
	if item.trait_of("zipper") and actor.posture == actor.Posture.STANDING and actor.current_strength < FORCE_STRENGTH: return false
	var target: Dictionary = item.hook_target(slot)
	return not target.is_empty() and actor._profile_contacts(target.profile, point, mount_height, false)

func available(actor, slot: StringName) -> bool:
	if not reaches(actor, slot, true): return false
	var item = actor.body.effective_binding_at(slot)
	if Plus.is_plus(item): return true
	if slot in Binding.HOOK_PULL_SITES: return _pull_accessible(actor,slot,item)
	if item.trait_of("prayer_sleeve"): return actor.body.can_unhook_bag()
	if item.trait_of("zipper"):
		return item.can_unzip(slot)
	if item.hook_assisted: return false
	return actor.body.allows_active(item, item.Method.SLIP, actor.dexterity_at(slot)) or (
		actor.body.allows_active(item, item.Method.STRUGGLE) and item.struggle_damage_limit(actor.struggle_strength_at(slot)) > 0.0)

func attach(actor, slot: StringName, restoring := false) -> bool:
	var item = actor.body.effective_binding_at(slot)
	if Plus.is_plus(item):
		return not restoring and Plus.finish(self,actor,slot)
	if remaining <= 0.0 or actor.zipper_hook: return false
	if not item or actor.body.covered_by_suit(slot): return false
	if item.trait_of("prayer_sleeve"):
		if restoring or not available(actor,slot): return false
		if quality != MAGNETIC and spend(actor,2.0): return false
		_show_feedback(Feedback.Cue.CATCH,actor.global_position)
		var success: bool = actor.body.take_off(slot)
		if success and quality == MAGNETIC: spend(actor,2.0)
		return success
	var zipper: bool = item.trait_of("zipper") > 0
	if restoring and slot in Binding.HOOK_PULL_SITES:
		if not _pull_accessible(actor,slot,item) or not _pull_in_range(actor,slot): return false
	elif restoring and zipper:
		# A player may have turned away since latching.
		if not item.can_unzip(slot) or actor.global_position.distance_to(interaction_point()) > actor.Footprint.CONTACT_REACH + PULL_DISTANCE:
			return false
	elif not (reaches(actor, slot, true) if restoring else available(actor, slot)):
		return false
	release()
	_actor = actor
	_slot = slot
	_attached = item
	actor.body.equipment_changed.connect(_check_attachment)
	if slot in Binding.HOOK_PULL_SITES:
		pull_origin = actor.global_position
		initial_height = 1
		bead_start = item.durability if slot == Binding.BEADS else 0.0
		actor.zipper_hook = self
		actor.queue_redraw()
	elif zipper:
		initial_height = actor._contact_heights(item.hook_target(slot).profile)
		pull_origin = actor.global_position
		actor.zipper_hook = self
		actor.queue_redraw()
	else:
		actor.body.set_assist_hook(item,self)
	set_physics_process(true)
	if not restoring:
		if quality != MAGNETIC and spend(actor,2.0): return false
		_show_feedback(Feedback.Cue.CATCH, actor.global_position)
	actor.body.settle_equipment(false)
	return true

func release() -> void:
	if not _attached: return
	var actor = _actor
	if is_instance_valid(actor):
		actor.body.equipment_changed.disconnect(_check_attachment)
	if is_instance_valid(actor) and actor.zipper_hook == self:
		if _slot == Binding.BEADS and remaining > 0.0:
			actor.body.remember_bead_hook(_attached,interaction_point(),pull_origin)
		actor.zipper_hook = null
		actor.queue_redraw()
	elif is_instance_valid(actor):
		actor.body.set_assist_hook(_attached,null)
	_attached = null
	_actor = null
	_slot = &""
	set_physics_process(false)
	if is_instance_valid(actor):
		actor.body.settle_equipment(false)

func _valid_zipper() -> bool:
	return is_instance_valid(_actor) and not _actor.being_escorted and _actor.body.effective_binding_at(_slot) == _attached \
		and not _actor.body.covered_by_suit(_slot) and _attached.can_unzip(_slot) and _actor.global_position.distance_to(pull_origin) <= PULL_DISTANCE + 0.05

func _above_latch(pose: int) -> bool:
	return _actor._contact_heights(_attached.hook_target(_slot).profile, pose) > initial_height

func supports_rise(target: int) -> bool:
	return _valid_zipper() and _above_latch(target)

func posture_settled() -> void:
	if _slot in Binding.HOOK_PULL_SITES: return
	if not _valid_zipper():
		release()
		return
	if _above_latch(_actor.posture):
		# Only a sustained pull during the rise turns an ordinary release into a snap.
		var offset: Vector2 = _actor.global_position - pull_origin
		var intent: Vector2 = _actor.tethered_motion(_actor.get_physics_process_delta_time())
		var forcing: bool = _actor.current_strength >= FORCE_STRENGTH and not _side_pull(offset) \
			and offset.normalized().dot(intent.normalized()) > 0.9
		_unzip(forcing)

func _side_pull(direction: Vector2) -> bool:
	return mount_height == Height.LOW and absf(direction.dot(inward.orthogonal())) > absf(direction.dot(inward))

func tension() -> float:
	if _slot == Binding.BEADS: return 1.0 - _attached.durability / 100.0
	if _slot == Binding.PLUG_CORE:
		var anchor := interaction_point()
		return clampf((_actor.global_position.distance_to(anchor) - pull_origin.distance_to(anchor)) / CORE_LENGTH, 0.0, 1.0)
	return clampf(_actor.global_position.distance_to(pull_origin) / PULL_DISTANCE, 0.0, 1.0)

func _pull_accessible(actor, slot: StringName, item: Binding) -> bool:
	if slot == Binding.PLUG_CORE:
		return actor.body.face_hook_exposed(slot) and actor.body.allows_active(item,Binding.Method.STRUGGLE)
	return actor.body.beads_accessible()

func _pull_in_range(actor, slot: StringName) -> bool:
	var extra := CORE_LENGTH if slot == Binding.PLUG_CORE else BEAD_LENGTH
	return actor.global_position.distance_to(interaction_point()) <= actor.Footprint.CONTACT_REACH + extra + 0.001

func _pull_valid() -> bool:
	return is_instance_valid(_actor) and not _actor.being_escorted and _actor.body.effective_binding_at(_slot) == _attached \
		and _pull_accessible(_actor,_slot,_attached) and _pull_in_range(_actor,_slot)

func _pull_away(input: Vector2, delta: float) -> void:
	if not _pull_valid():
		release()
		return
	var actor = _actor
	var motion := input.limit_length() * 12.0 * delta
	# Travel and progress share one anchor. A second cap around the actor's
	# starting position makes the final bead unreachable after an angled pull.
	var anchor := interaction_point()
	var start := pull_origin.distance_to(anchor)
	var limit := start + (CORE_LENGTH if _slot == Binding.PLUG_CORE else BEAD_LENGTH * bead_start / 100.0)
	var pos: Vector2 = actor.global_position
	var end := anchor + (pos + motion - anchor).limit_length(limit)
	if not actor.support_allows_pose(end,actor.marker.global_rotation,actor.posture): return
	actor.move_and_collide(end-pos,false,0.001)
	actor.queue_redraw()
	var distance: float = actor.global_position.distance_to(anchor) - start
	if _slot == Binding.PLUG_CORE:
		if distance >= CORE_LENGTH - 0.001:
			release()
			if actor.body.remove_binding(Binding.PLUG_CORE):
				_show_feedback(Feedback.Cue.SLIDE,actor.global_position)
				if quality == MAGNETIC: spend(actor,1.0)
		return
	var steps := clampi(floori((distance + .001) * 10.0 / BEAD_LENGTH),0,10)
	var remaining := 0.0 if distance >= limit-start-.001 else bead_start - steps * 10
	if remaining < _attached.durability:
		var previous: float = _attached.durability
		var pulled = _attached
		actor.body.pull_beads(_attached.durability - remaining)
		if quality == MAGNETIC and pulled.durability < previous: spend(actor,1.0)

func pull(input: Vector2, delta: float) -> void:
	if _slot in Binding.HOOK_PULL_SITES:
		_pull_away(input,delta)
		return
	if not _valid_zipper():
		release()
		return
	var tangent := inward.orthogonal()
	var sideways := input.dot(tangent)
	var side_pull := _side_pull(input)
	if not side_pull and _actor.current_strength < FORCE_STRENGTH: return
	var motion := (tangent * sideways * SIDE_SPEED if side_pull else input * FORCE_SPEED) * delta
	var offset: Vector2 = _actor.global_position - pull_origin
	motion = (offset + motion).limit_length(PULL_DISTANCE) - offset
	if motion.is_zero_approx() or not _actor.support_allows_pose(_actor.global_position + motion, _actor.marker.global_rotation, _actor.posture):
		return
	_actor.move_and_collide(motion, false, 0.001)
	if offset.is_zero_approx() and _actor.global_position != pull_origin:
		_actor.body.struggle_tension.emit(_attached, false)
	_actor.queue_redraw()
	var travel: Vector2 = _actor.global_position - pull_origin
	if side_pull:
		if absf(travel.dot(tangent)) >= PULL_DISTANCE - 0.001: _unzip(false)
	elif travel.length() >= PULL_DISTANCE - 0.001:
		_unzip(true)

func _show_feedback(cue: Feedback.Cue, point: Vector2) -> void:
	if not _feedback:
		_feedback = Feedback.new()
		add_child(_feedback)
	_feedback.play(cue, to_local(point))

func _unzip(forced: bool) -> void:
	var actor = _actor
	var slot := _slot
	var item = _attached
	release()
	if not actor.body.open_zipper(slot): return
	_show_feedback(Feedback.Cue.SNAP if forced else Feedback.Cue.SLIDE, actor.global_position)
	actor.zipper_opened.emit(forced)
	var retained: bool = actor.body.binding_at(slot) == item
	var zipper := Binding.zipper_label(slot) if retained or slot in Binding.SUIT_ZIPS else "拉链"
	var outcome := tr("%s崩开" if forced else "拉开了%s") % tr(zipper)
	if retained:
		outcome += tr("，还需卸下大臂加固带")
	else:
		outcome += tr("，%s脱落") % tr(item.display_name)
	var brief: String = "还需卸下大臂加固带" if retained else tr("%s脱落") % tr(item.display_name)
	actor.report_action(outcome, &"open", item, brief)
	if spend(actor,50.0 if forced else 25.0,false,true): return
	if forced and actor.posture == actor.Posture.STANDING:
		actor._lose_balance()

func _physics_process(_delta: float) -> void:
	_check_attachment()

func _check_attachment() -> void:
	if _slot in Binding.HOOK_PULL_SITES:
		if not _pull_valid(): release()
		return
	if is_instance_valid(_actor) and _actor.zipper_hook == self:
		if not _valid_zipper(): release()
	elif not is_instance_valid(_actor) or _actor.body.effective_binding_at(_slot) != _attached or not reaches(_actor, _slot, true):
		release()

func detail() -> Array:
	var description := "推车边缘" if mount_height == Height.LOW and not unlimited else "墙面"
	if quality == MAGNETIC: description = tr("借力剩余 %d 次，拉开拉链后脱落。") % int(remaining)
	return ["断裂的挂钩" if remaining <= 0.0 else condition(), "无法借力" if remaining <= 0.0 else description, Icon, "", "res://pixel_top/models/thin-hook.tscn", {"height": mount_height}]

# Sample the room side of solid wall runs. Reserve enough floor at the mount for
# the player to walk up and turn, even when the room rolled a large cabinet.
static func wall_sites(floor_node, blocked: Array[Rect2], rooms := ROOMS, half_width := 8.0) -> Dictionary:
	var sites := {}
	for room: String in rooms:
		sites[room] = []
	for wall: Rect2 in floor_node.walls:
		var vertical := wall.size.y > wall.size.x
		var tangent := Vector2.DOWN if vertical else Vector2.RIGHT
		var normal := Vector2.RIGHT if vertical else Vector2.DOWN
		# Limit the obstacle scan to the reach of either face of this wall.
		var strip := wall.grow(maxf(26.0, half_width))
		var nearby: Array[Rect2] = []
		for rect in blocked:
			if strip.intersects(rect, true): nearby.append(rect)
		var half_span := wall.size.dot(tangent) * 0.5
		var offset := -half_span + 16.0
		while offset <= half_span - 16.0:
			for side: float in [-1.0, 1.0]:
				var facing := normal * side
				var mount := wall.get_center() + tangent * offset + facing * (wall.size.dot(normal) * 0.5 + 0.5)
				var approach := mount + facing * 14.0
				var room: String = floor_node.location_at(approach)
				if not sites.has(room) or floor_node.location_at(mount) != room:
					continue
				var access := Rect2(mount, Vector2.ZERO).expand(mount + facing * 25.0)
				access = access.grow_individual(tangent.x * half_width, tangent.y * half_width, tangent.x * half_width, tangent.y * half_width)
				if nearby.any(func(rect: Rect2): return rect.intersects(access, true)):
					continue
				sites[room].append([mount, facing])
			offset += 3.0
	return sites
