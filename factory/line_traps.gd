extends Node2D

signal removed(strip: Rect2)

const Terms := preload("res://factory/terms.gd")

const Layout := preload("res://factory/line_layout.gd")
const Art := preload("res://factory/line_art.gd")
const Actor := preload("res://player/player.gd")
const Field := preload("res://factory/playfield.gd")
const Gate := preload("res://factory/alarm_gate.gd")
const Inventory := Actor.Inventory
const Pose := Actor.Posture
const PERIOD := 7.0
const RESET := 30.0
const REACH := 24.0

class Device:
	# Generated strips are horizontal or vertical, with endpoints in ascending order.
	var trigger_area: Rect2
	var bolt_area: Rect2
	var strip: Rect2:
		set(value):
			strip=value
			trigger_area=value.grow(34)
			bolt_area=value.grow(10)
	var room: String
	var kind: int
	var powered := false
	var indicated_kind: int:
		get: return kind % 3 + 1 if kind and not powered and Terms.rank("line_shift") else kind
	var title: String:
		get: return "红外线" if kind else "绊线"
	var height: int:
		get: return Actor.Item.Height.LOW if indicated_kind<=1 else (Actor.Item.Height.MEDIUM if indicated_kind==2 else Actor.Item.Height.HIGH)
	var clock: float
	var cooldown := 0.0
	var spent := false
	var scanned := false
	var pulse := 0.0
	var crossed := false
	var flash_at: Vector2
	func nearest(point: Vector2) -> Vector2:
		return point.clamp(strip.position,strip.end)

var stage
var actor: Actor
var sight
var encounter
var surfaces: Array[Rect2]
var devices: Array[Device]=[]
var locks := {}
var previous: Vector2
var tier: int:
	get: return maxi(0,encounter.alert.tier-1)
var focus: Device:
	get: return stage.perception.selected_line

func install(world,access) -> void:
	stage=world
	actor=stage.player
	sight=stage.get_node("Sight")
	encounter=stage.get_node("PatrolEncounter")
	previous=actor.global_position
	z_index=2
	process_physics_priority=2
	for row in Layout.choose(stage,access,surfaces):
		var device:=Device.new()
		device.strip=row[0]
		device.room=row[1]
		device.kind=row[2]
		device.clock=row[3]
		device.powered=active(device)
		devices.append(device)
	surfaces.clear()

func reveal() -> int:
	var count:=0
	for d in devices:
		if d.spent or d.scanned or not sight.can_see(d.nearest(actor.global_position),true,true):continue
		d.scanned=true
		count+=1
	return count

func active(d: Device) -> bool:
	return not d.spent and d.cooldown<=0 and (d.kind==0 or d.clock<3+tier)

func _safe(kind: int) -> bool:
	if kind>0 and actor.invisible_left>0:return true
	var low:=actor.posture in [Pose.SITTING,Pose.SUPINE]
	var jump:=actor.posture==Pose.STANDING and actor.step.active
	match kind:
		# The last segment of a jump moves the actor before the step switches off.
		0:return low or jump or actor.jump_landing_frame == Engine.get_physics_frames()
		1:return jump
		2:return low
		_:return actor.posture!=Pose.STANDING

func _physics_process(delta: float) -> void:
	_advance_locks(delta)
	var at:=actor.global_position
	var walk:=not actor.being_escorted and not actor.bed.transferring and previous.distance_squared_to(at)<32*32
	for d in devices:
		if d.pulse>0:d.pulse=maxf(0,d.pulse-delta)
		if d.spent:
			if d.kind==0 and d.cooldown>0:
				d.cooldown=maxf(0,d.cooldown-delta)
				if d.cooldown==0:
					d.spent=false
					d.crossed=d.nearest(at).distance_squared_to(at)<=4
			continue
		d.clock=fmod(d.clock+delta,PERIOD)
		if d.cooldown>0:d.cooldown=maxf(0,d.cooldown-delta)
		if d.kind:
			var powered := active(d)
			if powered and not d.powered: d.kind = d.indicated_kind
			d.powered = powered
		if not walk or not d.trigger_area.has_point(at):
			d.crossed=false
			continue
		# Crossing the centre plane counts once. Landing beyond it does not recheck a jump.
		var near:=d.nearest(at)
		var gap:=near.distance_squared_to(at)
		if gap>4:d.crossed=false
		if d.crossed or not active(d) or _safe(d.kind):continue
		var hit=Geometry2D.segment_intersects_segment(previous,at,d.strip.position,d.strip.end) if at!=previous else null
		if hit==null and gap>.25:continue
		d.crossed=true
		_trigger(d,near if hit==null else hit)
	previous=actor.global_position
	if focus and (actor.restraint_controls or not _reachable(focus)):stage.perception.close_detail()
	queue_redraw()

func decoy_crossed(origin: Vector2, at: Vector2) -> bool:
	for d in devices:
		if not d.strip.grow(5).has_point(at) or not active(d): continue
		var hit = Geometry2D.segment_intersects_segment(origin,at,d.strip.position,d.strip.end) if at!=origin else null
		if hit==null and d.nearest(at).distance_squared_to(at)>.25: continue
		_trigger(d,at if hit==null else hit,true)
		return true
	return false

func _trigger(d: Device, at: Vector2, projection := false) -> void:
	d.flash_at=at
	d.pulse=.65
	if focus:stage.perception.close_detail()
	var bypass := projection and Terms.rank("tamper")>0
	if d.kind==0:
		d.spent=not bypass
		d.cooldown=0.0 if bypass else Terms.factor("rearm")
		if projection:
			actor.action_reported.emit("替身触发了绊线",&"enemy")
			queue_redraw()
		else:
			actor._lose_balance()
			encounter.alert.trip_wire(actor.body,encounter.rng)
			encounter.report_device_hit(10.0)
			actor.action_reported.emit("踩中绊线",&"enemy")
	else:
		if not bypass:
			d.cooldown=RESET
			d.powered=false
		var band:=tier
		_seal(d,10.0+5.0*band)
		if not projection: encounter.report_device_hit(10.0)
		encounter.trigger_alarm(at,Gate.ALARM_POINTS[band],tr("替身触发了%s") % tr(d.title) if projection else tr(d.title),Gate.RESPONSE_RANGE)
	stage.traps.after_trigger(at,projection,-1,d.kind!=0)

func _seal(d: Device, duration: float) -> void:
	for door in Layout.near_doors(stage,d.strip,d.room):
		if locks.has(door):
			locks[door].left=maxf(locks[door].left,duration)
		else:locks[door]={"left":duration,"waiting":true,"temporary":false}
	_advance_locks(0)

func _advance_locks(delta: float) -> void:
	if locks.is_empty():return
	for door in locks.keys():
		var row: Dictionary=locks[door]
		row.left-=delta
		if row.left<=0:
			if row.temporary and door.has_lock:door.unlock()
			locks.erase(door)
		elif row.waiting:
			if encounter._occupied_doorway(door) or door.is_gripped():continue
			var was_locked:bool=door.has_lock
			if door.secure_after_escort(actor):
				row.waiting=false
				row.temporary=not was_locked
		elif not door.has_lock:
			# Opening the temporary lock by hand or spell ends the seal immediately.
			locks.erase(door)

func overlaps(at: Vector2) -> bool:
	for d in devices:
		if (not d.spent or (d.kind==0 and d.cooldown>0)) and d.nearest(at).distance_squared_to(at)<24*24:return true
	return false

func custody() -> void:
	_advance_locks(INF)
	if focus:stage.perception.close_detail()
	previous=actor.global_position

func bolt_hit(start:Vector2, end:Vector2, closest:float) -> Array:
	var target:Device
	var bounds:=Rect2(start,Vector2.ZERO).expand(end)
	for d in devices:
		if d.spent or not d.bolt_area.intersects(bounds,true):continue
		for index in 2:
			var point:=d.strip.position if index==0 else d.strip.end
			var t:=0.0 if start.distance_squared_to(point)<=16 else Geometry2D.segment_intersects_circle(start,end,point,4)
			if t>=0 and t<closest:
				target=d
				closest=t
	return [target,closest] if target else []

func destroy(d: Device, at: Vector2) -> void:
	if d.spent:return
	d.spent=true
	removed.emit(d.strip)
	d.flash_at=at
	d.pulse=.45
	if focus==d:stage.perception.close_detail()
	actor.action_reported.emit(tr("%s已拆除") % tr(d.title),&"info")

func _blade() -> int:
	for slot in [Inventory.Slot.LEFT_HAND,Inventory.Slot.RIGHT_HAND]:
		var item:=actor.inventory.item_at(slot)
		if not item or not actor.inventory.slot_enabled(slot) or not item.usable():continue
		if item.is_shard or item.supply_id==&"knife" or item in actor.magic_knives:
			return slot
	return -2 if actor.direct_blade() else -1

func _can_remove() -> bool:
	if not focus or focus.kind!=0 or focus.spent or actor.locked or actor.restraint_controls or actor.escape.target or actor.transfer_destination>=0:return false
	if actor.recovery_stage()<Actor.Recovery.ACTION:return false
	return true

func _within_reach(at:Vector2) -> bool:
	return at.distance_to(actor.global_position)<=REACH and sight.room.clear_between(actor.global_position,at)

func can_cut() -> bool:
	return _can_remove() and _within_reach(focus.nearest(actor.global_position)) and _blade()!=-1

func release_point() -> Vector2:
	if not _can_remove() or actor.body.palm_finger_count or actor.inventory.handle_slot>=0:return Vector2.INF
	for hand in [Inventory.Slot.LEFT_HAND,Inventory.Slot.RIGHT_HAND]:
		if not actor.inventory.slot_enabled(hand) or actor.inventory.item_at(hand):continue
		for at:Vector2 in [focus.strip.position,focus.strip.end]:
			if _within_reach(at):return at
	return Vector2.INF

func unfasten() -> void:
	var at:=release_point()
	if at.is_finite():_remove_wire(at)

func cut() -> void:
	if not can_cut():return
	_spend_blade()
	_remove_wire(focus.nearest(actor.global_position))

func _spend_blade() -> void:
	var slot:=_blade()
	if slot==-2:actor.magic_knife.use_once()
	else:actor.inventory.use_held(slot)

func can_cut_anchor() -> bool:
	var source = actor.tow_source
	return is_instance_valid(source) and source.iron and not actor.locked and not actor.restraint_controls and actor.recovery_stage()>=Actor.Recovery.ACTION and _blade()!=-1

func cut_anchor() -> void:
	if not can_cut_anchor(): return
	var source = actor.tow_source
	_spend_blade()
	source.special.cancel(source)
	actor.voluntary_action.emit()
	actor.action_resolved.emit(true)
	actor.action_reported.emit("钢索已切断",&"info")

func _remove_wire(at:Vector2) -> void:
	actor.voluntary_action.emit()
	destroy(focus,at)
	actor.action_resolved.emit(true)

func inspect_at(screen: Vector2) -> bool:
	if not Field.rect(get_viewport_rect().size).has_point(screen) or actor.restraint_controls:return false
	var at:=get_global_transform_with_canvas().affine_inverse()*screen
	for d in devices:
		if d.spent or d.nearest(at).distance_to(at)>5:continue
		if not _reachable(d):continue
		stage.perception.show_line(d)
		return true
	if focus:stage.perception.close_detail()
	return false

func _reachable(d:Device) -> bool:
	var at:=d.nearest(actor.global_position)
	return actor.global_position.distance_to(at)<(125 if d.scanned else 60) and sight.can_see(at,d.scanned,true)

func snapshot() -> Dictionary:
	var rows:={}
	for d in devices:
		rows[d.strip.position]=[d.clock,d.cooldown,d.spent,d.scanned,d.crossed]
		if d.kind and Terms.rank("line_shift"):
			rows[d.strip.position].append_array([d.kind,d.powered])
	var seals:={}
	for door in locks:seals[stage.openables.find(door)]=locks[door].duplicate()
	return {"rows":rows,"seals":seals}

static func valid_snapshot(data:Variant,door_count:int) -> bool:
	if not data is Dictionary:return false
	if data.is_empty():return true
	if not data.get("rows") is Dictionary or not data.get("seals") is Dictionary:return false
	for point in data.rows:
		var row=data.rows[point]
		if not point is Vector2 or not point.is_finite() or not row is Array or row.size() not in [5,7]:return false
		if row.size()==7 and (not row[5] is int or row[5] not in [1,2,3] or not row[6] is bool):return false
		if not row[0] is float or not (row[0]>=0 and row[0]<PERIOD):return false
		if not row[2] is bool or not row[3] is bool or not row[4] is bool:return false
		if not row[1] is float or not (row[1]>=0 and row[1]<=(120.0 if row[2] else RESET)):return false
	for index in data.seals:
		if not index is int or index<0 or index>=door_count:return false
		var seal=data.seals[index]
		if not seal is Dictionary or not seal.get("left") is float or not (seal.left>0 and seal.left<=20):return false
		if not seal.get("waiting") is bool or not seal.get("temporary") is bool:return false
	return true

func restore(data:Dictionary) -> void:
	previous=actor.global_position
	if data.is_empty():return
	for d in devices:
		var row=data.rows.get(d.strip.position)
		if not row:continue
		d.clock=row[0]
		d.cooldown=row[1]
		d.spent=row[2]
		d.scanned=row[3]
		d.crossed=row[4]
		if d.kind and row.size()==7:
			d.kind=row[5]
			d.powered=row[6]
		else:
			d.powered=active(d)
	for index in data.seals:locks[stage.openables[index]]=data.seals[index].duplicate()

func _draw() -> void:
	var viewer:=actor.global_position
	for d in devices:
		if d.spent and d.pulse<=0:continue
		if d.nearest(viewer).distance_squared_to(viewer)>380*380:continue
		if sight.can_see(d.strip.get_center(),d.scanned,true):Art.paint(self,d)
