extends Node2D

signal destroyed

const Rooms := preload("res://factory/rooms.gd")
const Actor := preload("res://player/player.gd")
const Patrol := preload("res://factory/patrol.gd")
const Art := preload("res://factory/capture_arm_art.gd")
const Controls := preload("res://factory/capture_arm_controls.gd")
enum Phase { IDLE, AIM, EXTEND, HOLD, RETURN, COOL, BROKEN }
const HP := [10.0,15.0,20.0]
const LEGACY_HP := [12.0,18.0,24.0]
const AIM := [1.2,.9,.7]
const INTERVAL := [8.0,6.0,5.0]
const RECOVERY := [8.0,6.0,4.0]
const STRIKE := .23
const RETRACT := .38
const SLIDE := .28
const CLOSE := .16
const HIT_RADIUS := 8.0
const MACHINES := ["robot-jig","test-platform","conveyor"]
var actor: Actor
var encounter
var sight
var room: String
var tier := 0
var hp: float = HP[0]
var reach := 80.0
var phase := Phase.IDLE
var left := 0.0
# The firing point remains the range origin and the save key. The socket is recessed behind it.
var socket := Vector2.ZERO
var tip := Vector2.ZERO
var aim := Vector2.ZERO
var scanned := false
var flash := 0.0
var clock := 0.0
var controls: Controls
var protected_points := PackedVector2Array()

# Use the same reachability grid as floor pickups. Local offsets rotate with each cabinet.
static func install(stage, access) -> void:
	var floor_map = stage.get_node("Floor")
	var mounts := {}
	for box in stage.containers:
		if box.passcode:
			mounts[box.room] = [box.global_position,box.rotation,Vector2(13,13)]
	for entry in floor_map.active_plan.furnishings:
		if entry[0] not in MACHINES: continue
		var pos: Vector2 = floor_map.world(entry[1],entry[2])
		var dims: Array = floor_map.active_plan.furniture_sizes[entry[0]]
		mounts[floor_map.location_at(pos)] = [pos,0.0,Vector2(dims[0],dims[1])*floor_map.PLAN_SCALE*.5]
	for name in mounts:
		var m: Array = mounts[name]
		var half: Vector2 = m[2]
		var best := Vector2.INF
		var recess := Vector2.ZERO
		var score := -1.0
		for local in [Vector2(half.x+10,4),Vector2(-half.x-10,4),Vector2(0,half.y+11),Vector2(0,-half.y-11)]:
			var at: Vector2 = m[0] + local.rotated(m[1])
			if floor_map.location_at(at) != name or not access.contains(at): continue
			var distance: float = stage.player.global_position.distance_to(at)
			for vent in stage.ducts: distance = minf(distance,vent.global_position.distance_to(at))
			for gate in stage.alarm_gates: distance = minf(distance,gate.global_position.distance_to(at))
			if distance > score:
				score = distance
				best = at
				var inset := half - Vector2(6,6)
				recess = (local.clamp(-inset,inset)-local).rotated(m[1])
		if score >= 40.0: _mount(stage,name,best,recess)
	# Search both sides of narrow passages, avoiding doors and vent landings.
	var passages := 0
	for patch in floor_map.patches:
		if patch.name!=Rooms.HALL:continue
		var area: Rect2 = patch.area
		var width := minf(area.size.x,area.size.y)
		if width>73 or maxf(area.size.x,area.size.y)<135: continue
		var side := Vector2.RIGHT if area.size.x < area.size.y else Vector2.DOWN
		for sign_value in [-1,1]:
			var at:Vector2 = area.get_center() + side*sign_value*(width*.5-14)
			if not access.contains(at) or access.contains(at+side*sign_value*14):continue
			var safe:bool = stage.player.global_position.distance_to(at)>170
			for obj in stage.ducts + stage.get_node("Doors").get_children() + stage.capture_arms:
				if obj.global_position.distance_to(at)<100:
					safe=false
					break
			if safe:
				_mount(stage,Rooms.HALL,at,side*sign_value*14)
				passages+=1
				break
		if passages==2:break
	if stage.capture_arms.is_empty():return
	var ui := Controls.new()
	stage.get_node("Overlay/Location").add_child(ui)
	for arm in stage.capture_arms: arm.controls = ui

static func _mount(stage, location: String, at: Vector2, recess: Vector2) -> void:
	var arm = new()
	arm.socket = recess
	arm.actor = stage.player
	arm.encounter = stage.get_node("PatrolEncounter")
	arm.sight = stage.get_node("Sight")
	arm.room = location
	for site in stage.ducts + stage.alarm_gates.keys():
		if site.global_position.distance_to(at)<154:
			arm.protected_points.append(site.global_position)
	arm.position = at
	arm.z_index = 3
	arm.process_physics_priority = 3
	arm.hide()
	stage.add_child(arm)
	stage.capture_arms.append(arm)
	arm._grade()

func _grade() -> void:
	var next := 2 if encounter.alert.value >= 90 else (1 if encounter.alert.value >= 40 else 0)
	if next == tier:return
	hp = hp / HP[tier] * HP[next]
	tier = next
	reach = (2.0 + tier*.5)*Patrol.UNITS_PER_METRE

func deployment() -> float:
	match phase:
		Phase.AIM: return smoothstep(0.0,SLIDE,AIM[tier]-left)
		Phase.EXTEND,Phase.HOLD: return 1.0
		Phase.RETURN: return smoothstep(0.0,CLOSE,left)
	return 0.0

func pivot_offset() -> Vector2:
	return socket*(1.0-deployment())

func bolt_target() -> bool:
	return hp>0 and (scanned or phase in [Phase.AIM,Phase.EXTEND,Phase.HOLD,Phase.RETURN])

func reveal() -> int:
	if scanned or phase == Phase.BROKEN or not sight.can_see(global_position,true,true): return 0
	scanned = true
	queue_redraw()
	return 1

func _clear(to: Vector2) -> bool:
	return sight.room.clear_between(global_position,to)

func _can_target(target: Vector2, distance_squared: float) -> bool:
	if distance_squared > reach*reach or actor.capture_arm or actor.being_escorted or actor.zipper_hook or actor.seat or actor.bed.transferring or actor.invisible_left>0 or actor.exhausted:
		return false
	for point in protected_points:
		if point.distance_squared_to(target)<32.0*32.0:return false
	return _clear(target)

func _physics_process(delta: float) -> void:
	var target := actor.global_position
	var at := target - global_position
	var distance_squared := at.length_squared()
	if (phase==Phase.IDLE or phase==Phase.BROKEN) and distance_squared>380.0*380.0:
		visible = false
		return
	clock += delta
	flash = maxf(0,flash-delta)
	if phase==Phase.AIM and not _can_target(target,distance_squared):
		release()
	left = maxf(0,left-delta)
	match phase:
		Phase.IDLE:
			_grade()
			if _can_target(target,distance_squared):
				phase = Phase.AIM
				aim = at
				left = AIM[tier]
		Phase.AIM:
			if left<=0:
				phase = Phase.EXTEND
				left = STRIKE
			elif left>.28: aim = at
		Phase.EXTEND:
			var old := tip
			tip = aim*(1.0-pow(left/STRIKE,2))
			var touch := Geometry2D.get_closest_point_to_segment(at,old,tip)
			if not _clear(global_position+tip):
				tip=old
				release()
			elif touch.distance_squared_to(at)<=(Actor.RIM_RADIUS+2)**2 and not (actor.posture==Actor.Posture.STANDING and actor.step.active) and _can_target(target,distance_squared):
				phase = Phase.HOLD
				tip = at
				left = INTERVAL[tier]
				actor.pin_to_arm(self)
				controls.attach(self)
			elif left<=0: release()
		Phase.HOLD:
			if actor.being_escorted or distance_squared>(reach+5)*(reach+5) or not _clear(target):
				release()
			else:
				tip = at
				if left<=0:
					left = INTERVAL[tier]
					actor.preserve_arm_cast()
					var slot: StringName = encounter.alert.add_random(actor.body,encounter.rng,false)
					if slot:
						actor.action_reported.emit(tr("机械臂 · ")+tr(actor.body.binding_at(slot).display_name),&"enemy")
				controls.advance(delta)
		Phase.RETURN:
			tip = aim*smoothstep(CLOSE,RETRACT,left)
			if left<=0:
				phase = Phase.COOL
				left = RECOVERY[tier]
		Phase.COOL:
			if left<=0:phase=Phase.IDLE
	var concealed := phase in [Phase.IDLE,Phase.COOL] and not scanned
	visible = not concealed and (phase == Phase.HOLD or sight.can_see(global_position,scanned,true))
	if visible:queue_redraw()

func release() -> void:
	if actor.capture_arm == self:
		controls.detach()
		actor.capture_arm = null
	# A cancelled lock closes from the current slide position, even on the first frame.
	left = CLOSE*clampf((AIM[tier]-left)/SLIDE,0,1) if phase==Phase.AIM else RETRACT
	aim = tip
	phase = Phase.RETURN

func take_hit(amount: float) -> void:
	if phase==Phase.BROKEN:return
	var before := hp
	hp = maxf(0,hp-amount)
	actor.reveal_on_damage(before - hp)
	flash = .19
	if hp<=.0001:
		hp = 0
		release()
		phase = Phase.BROKEN
		left = .8
		destroyed.emit()
		actor.action_reported.emit("机械臂已损毁",&"enemy")
	queue_redraw()

func snapshot() -> Dictionary:
	var data := {"phase":phase,"hp":hp,"max_hp":HP[tier],"tier":tier,"aim":aim,"tip":tip,"left":left,"scanned":scanned}
	if phase==Phase.HOLD: data.pull=controls.snapshot()
	return data

static func valid_snapshots(rows: Variant) -> bool:
	if not rows is Dictionary:return false
	var held := false
	for at in rows:
		var row = rows[at]
		if not at is Vector2 or not at.is_finite() or not row is Dictionary:return false
		if not row.get("tier") is int or row.tier<0 or row.tier>=HP.size():return false
		if row.get("phase") not in Phase.values() or not row.get("scanned") is bool:return false
		if row.has("max_hp") and (not row.max_hp is float or row.max_hp!=HP[row.tier]):return false
		if not row.get("hp") is float or not (row.hp>=0 and row.hp<=row.get("max_hp",LEGACY_HP[row.tier])):return false
		if (row.phase==Phase.BROKEN)!=(row.hp==0):return false
		if not row.get("left") is float or not is_finite(row.left) or row.left<0:return false
		if not row.get("aim") is Vector2 or not row.aim.is_finite() or not row.get("tip") is Vector2 or not row.tip.is_finite():return false
		if row.phase!=Phase.HOLD:continue
		if held or not row.get("pull") is Dictionary:return false
		held=true
		if not valid_pull(row.pull):return false
	return true

static func valid_pull(pull: Dictionary) -> bool:
	if pull.is_empty():return true
	if not pull.get("rng") is int or not pull.get("used") is bool or not pull.get("muscle") is bool:return false
	if not pull.get("round") is Dictionary or not pull.round.has_all(Controls.Round.SAVE_FIELDS):return false
	var state: Dictionary = pull.round
	if state.active_side not in [0,1] or not state.zones is Array or state.zones.size()!=2 or not state.held is Array or state.held.size()!=2:return false
	return true

func restore(data: Dictionary) -> void:
	if data.is_empty():return
	phase=data.phase
	tier=data.tier
	reach=(2.0+tier*.5)*Patrol.UNITS_PER_METRE
	# Older snapshots omitted the maximum. Keep the same fraction of health.
	hp=data.hp if data.has("max_hp") else data.hp/LEGACY_HP[tier]*HP[tier]
	left=data.left
	aim=data.aim
	tip=data.tip
	scanned=data.scanned
	if phase==Phase.HOLD:
		actor.capture_arm=self
		controls.attach(self,data.pull)
	queue_redraw()

func _draw() -> void:
	Art.paint(self)
