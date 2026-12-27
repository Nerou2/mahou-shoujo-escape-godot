extends RefCounted

const Notes := preload("res://factory/map_annotations.gd")
var notes: Notes

const Fixture := preload("res://search_fixture.gd")
const Spring := preload("res://factory/mana_spring.gd")
const Hook := preload("res://pixel_top/thin_hook.gd")
const Vent := preload("res://factory/wall_vent.gd")
const Crevice := preload("res://factory/wall_crevice.gd")
const FloorPlan := preload("res://search_floor.gd")
const Ink := Color("#0a1022")
const Water := Color("#65d4ff")
const Lilac := Color("#ecb7ff")
const Metal := Color("#bacee9")
const Amber := Color("#ffcc74")
const Mint := Color("#75efd0")

enum Kind { CLOSED, OPEN, LOCKED, EMPTY, MANA, HOOK, VENT, CRACK, NONE, PIN }
const Titles := ["关闭", "打开", "上锁", "搜空", "魔力漩涡", "挂钩", "通风口", "墙缝"]

signal changed
# Both maps share the same discovered stationary fixtures. Only positions are cached.
var sites: Dictionary[Node2D, Vector2] = {}
# Temporary navigation choice shared by both views, never a source of discovery.
var tracked: Node2D
# 两张地图共用一个临时路标。它没有设施类别，因而不会进入筛选统计或发现记录。
class Waypoint:
	extends Node2D

var _waypoint: Waypoint
# Pair order is stable for the saved layout and independent of grille damage.
var routes: Dictionary[int, PackedVector2Array] = {}

var route_by_vent: Dictionary[Node2D, int] = {}

func remember_duct(pair: int, ducts: Array, paths: Array) -> void:
	if routes.has(pair): return
	var line := PackedVector2Array([sites[ducts[pair*2]]])
	if pair < paths.size():
		var path: Array = paths[pair]
		for i in range(1,path.size()-1):
			line.append(Vector2(path[i][0],path[i][1]))
	line.append(sites[ducts[pair*2+1]])
	routes[pair] = line
	route_by_vent[ducts[pair*2]] = pair
	route_by_vent[ducts[pair*2+1]] = pair
	changed.emit()

func mark_position(point: Vector2, map: Control) -> void:
	if not point.is_finite(): return
	if not is_instance_valid(_waypoint):
		_waypoint = Waypoint.new()
		map.add_child(_waypoint)
	sites[_waypoint] = point
	tracked = _waypoint
	changed.emit()

func toggle_tracking(site: Node2D) -> void:
	if site == null or not sites.has(site): return
	if not site is Waypoint and kind(site) == Kind.NONE: return
	if tracked is Waypoint: sites.erase(tracked)
	tracked = null if tracked == site else site
	changed.emit()

func _spring_changed(site: Spring) -> void:
	if tracked == site and site.remaining <= 0: tracked = null
	changed.emit()

func discover(subject: Node2D) -> void:
	if subject is Fixture and subject.searchable:
		subject.door.open_changed.connect(changed.emit)
		subject.door.lock_changed.connect(changed.emit)
		subject.item_taken.connect(changed.emit.unbind(1))
		subject.restocked.connect(changed.emit)
	elif subject is Spring:
		subject.visibility_changed.connect(_spring_changed.bind(subject))
	elif subject is Hook:
		subject.broken.connect(changed.emit)
	elif not (subject is Vent or subject is Crevice):
		return
	sites[subject] = (subject.global_position - FloorPlan.OFFSET) / FloorPlan.PLAN_SCALE
	subject.tree_exiting.connect(_forget.bind(subject), CONNECT_ONE_SHOT)
	changed.emit()

func _forget(subject: Node2D) -> void:
	if tracked == subject: tracked = null
	if route_by_vent.has(subject):
		routes.erase(route_by_vent[subject])
		route_by_vent.erase(subject.other)
		route_by_vent.erase(subject)
	sites.erase(subject)
	changed.emit()

static func kind(subject: Node2D) -> Kind:
	if subject is Notes.Pin: return Kind.PIN
	if subject is Fixture:
		if subject.searched: return Kind.EMPTY
		if subject.door.has_lock: return Kind.LOCKED
		return Kind.OPEN if subject.door.opened else Kind.CLOSED
	if subject is Spring: return Kind.MANA if subject.remaining > 0 else Kind.NONE
	if subject is Hook: return Kind.HOOK if subject.remaining > 0 else Kind.NONE
	if subject is Vent: return Kind.VENT
	if subject is Crevice: return Kind.CRACK
	return Kind.NONE

static func description(subject: Node2D) -> String:
	if subject is Notes.Pin: return subject.label()
	if subject is Waypoint: return "自定义标记"
	var icon := kind(subject)
	if icon == Kind.NONE: return ""
	if subject is Fixture:
		var status: String = Titles[icon]
		if icon==Kind.CLOSED: status = "开过 · 已关上" if subject.opened_once else "未打开"
		return subject.title()+" · "+status
	if subject is Hook: return subject.condition()
	if subject is Spring: return subject.interaction_label(null, -1)
	return Titles[icon]

# Screen-space glyphs stay legible independently of map zoom.
static func site_symbol(canvas: CanvasItem, at: Vector2, site: Node2D, scale: float) -> void:
	if site is Notes.Pin:
		Notes.icon(canvas,at,site,scale)
		return
	if site is Waypoint:
		var r := 7.0 * scale
		canvas.draw_circle(at, r + 1, Ink, true, -1, true)
		var diamond := PackedVector2Array([at + Vector2.UP*r, at + Vector2.RIGHT*r, at + Vector2.DOWN*r, at + Vector2.LEFT*r, at + Vector2.UP*r])
		canvas.draw_polyline(diamond, Mint, 2.0 * scale, true)
		canvas.draw_circle(at, 2.1 * scale, Color.WHITE, true, -1, true)
		return
	var icon := kind(site)
	if icon == Kind.NONE: return
	symbol(canvas,at,icon,scale)
	if site is Hook:
		canvas.draw_arc(at,9*scale,-PI/2,-PI/2+TAU*site.remaining/site.CAPACITY[site.quality],32,site.wear_color(),1.5*scale,true)
	if site is Fixture and site.opened_once and icon in [Kind.CLOSED,Kind.LOCKED]:
		var dot := at + Vector2(6,-6)*scale
		canvas.draw_circle(dot,4*scale,Ink,true,-1,true)
		canvas.draw_circle(dot,2.5*scale,Mint,true,-1,true)

static func symbol(canvas: CanvasItem, at: Vector2, icon: Kind, scale: float) -> void:
	canvas.draw_set_transform(at.round(), 0, Vector2.ONE * scale)
	canvas.draw_circle(Vector2.ZERO, 9, Ink, true, -1, true)
	match icon:
		Kind.CLOSED, Kind.OPEN, Kind.LOCKED, Kind.EMPTY:
			var tint := Amber
			if icon == Kind.OPEN: tint = Mint
			if icon == Kind.EMPTY: tint = Color("#a1afc6")
			if icon == Kind.LOCKED: tint = Color("#ff96a6")
			if icon != Kind.EMPTY: canvas.draw_rect(Rect2(-6,0,12,5), tint)
			match icon:
				Kind.OPEN:
					canvas.draw_line(Vector2(-6,-2),Vector2(5,-6),tint,2.5,true)
					canvas.draw_rect(Rect2(-1,0,2,2),Ink)
				Kind.LOCKED:
					canvas.draw_arc(Vector2(0,-1),3,PI,TAU,12,tint,2,true)
					canvas.draw_rect(Rect2(-6,-1,12,2),tint)
					canvas.draw_rect(Rect2(-1,1,2,3),Ink)
				Kind.EMPTY:
					canvas.draw_polyline(PackedVector2Array([Vector2(-5,0),Vector2(-1,4),Vector2(5,-4)]),tint,2.4,true)
				_:
					canvas.draw_rect(Rect2(-6,-4,12,3),tint)
					canvas.draw_rect(Rect2(-1,-2,2,4),Ink)
		Kind.MANA:
			canvas.draw_arc(Vector2.ZERO,5.6,-.5,4.8,20,Water,2.2,true)
			canvas.draw_arc(Vector2(1,0),3,2.7,TAU+.7,14,Water,1.8,true)
			canvas.draw_circle(Vector2.ZERO,1.5,Color.WHITE)
		Kind.HOOK:
			canvas.draw_circle(Vector2(3,-5),1.8,Lilac)
			canvas.draw_line(Vector2(3,-5),Vector2(3,2),Lilac,2.3,true)
			canvas.draw_arc(Vector2(-1,2),4,0,PI+.45,14,Lilac,2.3,true)
			canvas.draw_line(Vector2(-5,0),Vector2(-2,2),Lilac,2,true)
		Kind.VENT:
			canvas.draw_rect(Rect2(-6,-5,12,10),Metal,false,1.6)
			for y in [-2,1]: canvas.draw_rect(Rect2(-4,y,8,1.5),Metal)
		Kind.CRACK:
			canvas.draw_polyline(PackedVector2Array([Vector2(3,-6),Vector2(-3,0),Vector2(2,0),Vector2(-3,6)]),Color("#ffd8a8"),2.2,true)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
