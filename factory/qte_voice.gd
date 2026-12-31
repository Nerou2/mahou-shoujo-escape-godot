extends Control

const Pleasure := preload("res://player/pleasure.gd")
const Binding := preload("res://player/restraint.gd")
enum Beat { BEGIN, PROGRESS, MISS, REST, FREED, INTERRUPTED }
signal line_selected(group: StringName, index: int, beat: Beat)

# Rows follow the four pleasure stages, independent of the equipment-based voice tier.
const THOUGHTS := {
	Beat.PROGRESS: [
		["咦，动了。", "原来得往这边使劲。"],
		["好像松了点。", "刚才那个角度正好。"],
		["这下有点空隙了……", "刚才是怎么弄的？"],
		["松了点……", "再一下……"],
	],
	Beat.MISS: [
		["换个角度试试。", "刚才太急了。"],
		["怎么偏了……", "差一点就成了。"],
		["又走神了……", "怎么又在抖……"],
		["差一点……", "又没成……"],
	],
	Beat.REST: [
		["先喘口气。", "歇一会儿再试。"],
		["心跳好快。", "得把气喘匀了。"],
		["怎么还这么烫……", "脑子里乱糟糟的。"],
		["好累……", "缓一缓……"],
	],
	Beat.FREED: [
		["总算弄下来了。", "终于解开了。"],
		["松开了，真舒服。", "这下轻松多了。"],
		["终于不勒了……", "怎么还在发麻……"],
		["解开了……", "终于……"],
	],
}


const TIGHT_LINES := ["这么紧……", "唔……", "先让我换个姿势。"]
const TIGHT_PROGRESS := ["咦，刚才动了……", "呼，轻一点。", "再试一次就好。"]
const FITTED_LINES := ["嗯……能动一点了。", "我自己试试。", "刚才还不行的……"]
const LOOSE_LINES := ["松了一点……", "快了，等一下。", "嗯，再一下。"]
const HIGH_LINES := ["唔……", "嗯……", "呼……"]
const MISS_LINES := ["挣不开……", "唔。", "差一点……"]
const REST_LINES := ["呼……歇一下。", "好累。"]
const FREED_LINES := ["呼，终于松了。", "呼啊……"]
const UNBOUND_FREED_LINES := ["解开了。", "能动了。"]
const INTERRUPT_LINES := ["啊……！", "唔……！", "……！"]
const GROUPS := {
	&"tight": TIGHT_LINES,
	&"tight_progress": TIGHT_PROGRESS,
	&"fitted": FITTED_LINES,
	&"loose": LOOSE_LINES,
	&"high": HIGH_LINES,
	&"miss": MISS_LINES,
	&"rest": REST_LINES,
	&"freed": FREED_LINES,
	&"unbound_freed": UNBOUND_FREED_LINES,
	&"interrupted": INTERRUPT_LINES,
}

var window: Control
var blush := 0.0
var pulse: Tween
var rng := RandomNumberGenerator.new()
const Feed := preload("res://factory/action_feed.gd")
var feed := Feed.new()
var portrait: Feed.Portrait
var last_words := ""
var _last_sound := ""

func mount(panel: Control) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	add_child(feed)
	window = panel
	panel.draw.connect(func():
		if blush > 0.0:
			window.draw_rect(Rect2(Vector2.ZERO,window.size), Color("#ec619a",blush * .24))
	)

func _glow(amount: float) -> void:
	blush = amount
	window.queue_redraw()

func say(beat: Beat, state: Binding.State, actor: Feed.Actor, still_bound: bool) -> void:
	var tone := actor.voice_tier()
	var muffled: bool = actor.body.trait_of("mouth_bound") > 0
	var high := tone == Pleasure.ExpressionStage.BREATHLESS
	var group := &"tight"
	match beat:
		Beat.MISS: group = &"miss"
		Beat.REST: group = &"rest"
		Beat.FREED: group = &"freed" if still_bound or high else &"unbound_freed"
		Beat.INTERRUPTED: group = &"interrupted"
		_:
			if high: group = &"high"
			elif state >= Binding.State.LOOSE: group = &"loose"
			elif state == Binding.State.FITTED: group = &"fitted"
			elif beat == Beat.PROGRESS: group = &"tight_progress"
	var lines: Array = GROUPS[group]
	if muffled:
		match beat:
			Beat.REST, Beat.FREED: group = &"quiet_muffled"
			Beat.INTERRUPTED: group = &"tense_muffled"
			_: group = &"tense_muffled" if high else &"effort_muffled"
		lines = Feed.Barks.VOCALIZATIONS[group]
	var previous := lines.find(_last_sound)
	var pick := rng.randi_range(0, lines.size() - (2 if previous >= 0 else 1))
	if previous >= 0 and pick >= previous:
		pick += 1
	_last_sound = lines[pick]
	last_words = _last_sound
	if muffled:
		last_words = feed.barks.with_thought(_last_sound, THOUGHTS.get(beat, []), actor.pleasure.expression_stage())
	line_selected.emit(group, pick, beat)
	feed.post_speech(last_words, portrait, tone)
	accessibility_description = last_words
	if beat == Beat.INTERRUPTED:
		if pulse: pulse.kill()
		pulse = create_tween()
		pulse.tween_method(_glow, blush, 1.0, 0.12).set_trans(Tween.TRANS_SINE)
		pulse.tween_method(_glow, 1.0, 0.0, 0.72).set_trans(Tween.TRANS_SINE)

func reset() -> void:
	if pulse: pulse.kill()
	_glow(0.0)
	last_words = ""
	_last_sound = ""
	accessibility_description = ""
	feed.clear_messages()

