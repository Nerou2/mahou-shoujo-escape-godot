extends RefCounted

# Only the host owns this object. Each peer gets its own filtered view.
const READY_MS = 40000
const BRIEF_MS = 5300
const STEP_SECONDS = 15
var discussion_seconds = 20
var voting_seconds = 120
var preferred_count = 0
var round_count = 1
const BIND_MS = 28000
const SAB_MS = 35000
const GRACE = 30000
const GUARD_MS = 15000
const VENT_MS = 15000
const KNOT = "护结师"
const SLEUTH = "调查员"
const MASK = "伪装绑匪"
const COVER = "掩盖者"
var vote_counts = {}
var tally_roster = []
var tally_active = []
var tally_target = 0
var tally_tied = false
var tally_high = 0
const ENGINEER = "工程师"
const KEEPER = "守墓人"
const JUDGE = "法官"
const DETECTIVE = "侦探"
const SHERIFF = "警长"
const BELL = "铃铛"
const NEW_CREW = [DETECTIVE, SHERIFF, BELL]
const CLOSE_JOBS = [KNOT, DETECTIVE, SHERIFF]
const CREW_JOBS = [KNOT, SLEUTH, ENGINEER, KEEPER, JUDGE, DETECTIVE, SHERIFF, BELL]
const AUTO_REPORT_MS = 1000
var spent = {}
var tied_this_round = {}
var finding = ""
var bell_pending = []
var judge_spent = false
# There is at most one judge. Reassigned work cannot revoke an earned ability.
var judge_done = 0
var voted_identity = ""
const ENEMY_JOBS = [MASK, COVER]
var announced = -1
var announced_total = 0
var expanded = false
var masked = {}
var mask_ends = 0
var mask_ready = 0
var case_rooms = {}
var incident_id = 0
var clue = ""
var concealed = 0
var cover_end = 0
const COVER_COOLDOWN = 35000
var cover_ready = 0


# Each distinct role can be dealt once. Give larger groups more slots.
static func crew_slots(players, wolves):
	return mini(CREW_JOBS.size(), 2 + floori((players - 3) / 3.) + wolves - 1)


func _role_draw(pool, choices, limit):
	var enabled = choices.filter(func(job): return job in mode.enabled_jobs)
	for i in mini(limit, mini(pool.size(), enabled.size())):
		var job = _pick(enabled)
		if job in NEW_CREW:
			var capable = pool.filter(func(peer): return peer == room.me or room.net.updated37.has(peer))
			if capable.is_empty():
				continue
			var id = _pick(capable)
			pool.erase(id)
			roles[id] = job
		else:
			roles[_pick(pool)] = job


func _show_roles(packet, id, now):
	if phase == "play":
		if masked:
			packet.mask = masked.duplicate()
		if concealed and (id == room.me or id == concealed or not room.net.modern.has(id)):
			packet.hidden = concealed
		if id == concealed:
			packet.invisible_left = maxi(0, cover_end - now)
	match roles.get(id, ""):
		DETECTIVE, SHERIFF:
			packet.skill_spent = spent.has(id)
			if roles[id] == DETECTIVE and finding and phase != "end":
				packet.finding = finding
		KEEPER:
			if phase == "verdict" and voted_identity and alive(id):
				packet.grave = voted_identity
		JUDGE:
			packet.judge_spent = judge_spent
			packet.judge_left = maxi(0, 2 - judge_done)
		SLEUTH:
			if phase in ["talk", "vote", "tally", "verdict"] and (alive(id) or clue) and incident_id != concealed:
				packet.case_id = incident_id
				packet.clue = clue
		MASK:
			if phase == "play" and alive(id):
				packet.faces = roster.filter(func(peer): return peer not in impostors and alive(peer))
			packet.skill_left = maxi(0, mask_ready - now)
			packet.mask_left = maxi(0, mask_ends - now)
		COVER:
			packet.skill_spent = false
			packet.skill_left = maxi(0, cover_ready - now)
			packet.cover_target = 0  # Older clients must not display a manual action.
			packet.cover_left = maxi(0, cover_end - now)


func _record_scene(victim):
	# Only keep the last incident for this meeting. No paths or position history.
	if SLEUTH in roles.values():
		incident_id = victim
		case_rooms.clear()
		for peer in roster:
			if room.states.has(peer):
				case_rooms[peer] = mode.map.layout.location_at(room.position_of(peer))


func _inspect(id, x):
	if roles.get(id) != SLEUTH or not alive(id) or x == id or not alive(x):
		return
	if not incident_id or incident_id == concealed or clue or not case_rooms.has(x):
		return
	clue = "事发时 %s 在%s" % [room.nickname(x), case_rooms[x]]
	dirty = true


func _unmask():
	masked.clear()
	mask_ends = 0
	dirty = true


func _reveal():
	concealed = 0
	cover_end = 0
	dirty = true


func _cover(victim, now):
	if concealed or now < cover_ready or not reports.has(victim) or away.has(victim) or not room.states.has(victim):
		return
	cover_ready = now + COVER_COOLDOWN
	concealed = victim
	cover_end = now + 20000
	# Revoke visibility before sending the next role update.
	room.net.sync()
	dirty = true


var role_round = false
var roles = {}
var ward_target = 0
var ward_until = 0
var compact = false
var vent_at = {}
const TASKS = 12
# Each site has one regular job. Three non-emergency sites get a second
# activity first. Only the player who owns this route sees the extra types.
var current_site = {}
var previous_site = {}
const DARK_MS = 22000
const CORE_MS = [30000, 60000, 50000, 40000, 50000]
var mode
var room
var phase = ""
var epoch = 0
var deadline = 0
var roster = []
# Visitors never enter the participant list, team draw, ballots or score table.
var spectators = []
var causes = {}
var published_causes = {}
var panel_turn = 1
var returning_gear = {}
var spectator_cache = {}
var arriving = {}
var lobby_sync = {}


func accepts_spectators():
	return not contest and phase in ["brief", "play", "talk", "vote", "tally", "verdict"]


func watching(id):
	return not contest and (id in spectators or id in bound)


func live_pair(src, dst):
	if contest or phase != "play" or not alive(src) or puzzles.has(src) or src == dst:
		return false
	if dst == concealed or away.has(dst) or arriving.has(dst):
		return false
	if dst not in spectators and not (dst in bound and published_causes.has(dst)):
		return false
	if src != room.me and not room.net.updated39.has(src):
		return false
	if dst != room.me and not room.net.updated39.has(dst):
		return false
	return close_to(src, dst) and room.near(src, dst, mode.DISCOVERY)


var impostors = []
var ready = []
var bound = []
var voted_out = []
var reports = {}
var calls = []
var votes = {}
var jobs = {}
var departed_work = []
var announced_work = []
var puzzles = {}
var strike_at = {}
var away = {}
var tokens = {}
var reconnect_pos = {}
var done = 0
var total = 0
var fault = -1
var fail_at = 0
var sab_at = 0
var emergency_at = 0
var meeting_at = 0
var meeting_text = ""
var result = ""
var champions = []
var scored = []
var wolves_won = false


func scores():
	var result_ = {}
	for id in roster:
		var ticket = tokens.get(id, "host" if id == room.me else "")
		result_[id] = room.net.wolf_scores.get(ticket, 0)
	return result_


var dirty = false
var rate = {}
var rng = RandomNumberGenerator.new()


func setup(game):
	mode = game
	room = game.room
	rng.randomize()


func adjust_timer(talk, step):
	if not room.host or not mode.opened or phase or step not in [-1, 1]:
		return
	if talk:
		discussion_seconds = clampi(discussion_seconds + step * 5, 0, 120)
	else:
		voting_seconds = clampi(voting_seconds + step * STEP_SECONDS, 15, 300)


static func max_impostors(players):
	return clampi(floori((players - 1) * .5), 1, 3)


func count_for(players):
	if preferred_count == 0:
		return 2 if players >= 7 else 1
	return clampi(preferred_count, 1, max_impostors(players))


func adjust_count(step):
	if not room.host or not mode.opened or phase or step not in [-1, 1]:
		return
	var limit = max_impostors(room.net.profiles.size())
	preferred_count = clampi(mini(preferred_count, limit) + step, 0, limit)


var post_enabled = false
var contest = 0


func start(kind = 0):
	if room.card_table():
		return
	if not room.host or phase or room.net.profiles.size() < 4 or room.net.profiles.size() > 16:
		return
	for id in room.net.profiles:
		if not room.states.has(id) or room.down_now(id):
			return
	if kind and not mode.arena.allowed(kind):
		return
	contest = kind
	post_enabled = not contest and mode.post.supported(room)
	expanded = not contest and room.peers.keys().all(func(peer): return room.net.efficient.has(peer))
	epoch += 1
	compact = not contest and mode.roles_available()
	role_round = compact and mode.want_roles
	roster = room.net.profiles.keys()
	roster.sort()
	round_count = count_for(roster.size())
	ready = [1]
	tokens = room.net.secrets.duplicate()
	_phase("ready", READY_MS)
	publish()


func _phase(name, duration = 0):
	phase = name
	if name == "verdict":
		announced = done
		announced_total = total
	deadline = Time.get_ticks_msec() + duration if duration else 0
	dirty = true


func _pick(items):
	return items.pop_at(rng.randi_range(0, items.size() - 1))


# Assign one private waypoint at a time. Do not move another player's
# waypoint mid-task. Pick the least occupied different room first.
func _next_site(id, previous):
	var loads = {}
	for site in range(3 if id in impostors else 1, mode.map.points.size()):
		if site != previous:
			loads[site] = 0
	for peer in jobs:
		if peer == id or away.has(peer) or jobs[peer].is_empty():
			continue
		var site = current_site[peer]
		if loads.has(site):
			loads[site] += 1
	var best = loads.values().min()
	var available = loads.keys().filter(func(site): return loads[site] == best)
	if available.size() > 1:
		available.erase(previous_site.get(id, -1))
	previous_site[id] = previous
	return _pick(available)


func _assign_routes(crew):
	for id in crew:
		var modern = id == room.me or room.net.efficient.has(id)
		var pool = range(TASKS if modern else 9)
		var games = []
		while pool:
			games.append(_pick(pool))
		while games.size() < TASKS:
			games.append(games[games.size() - 9])
		current_site[id] = _next_site(id, 0)
		jobs[id] = games
		if id not in impostors:
			total += TASKS


func _deal(now):
	room.net.store_lounge()
	if contest:
		mode.arena.deal(self)
		_phase("brief", BRIEF_MS)
		return
	var bag = roster.duplicate()
	for i in round_count:
		impostors.append(_pick(bag))
	if role_round:
		_role_draw(bag.duplicate(), CREW_JOBS, crew_slots(roster.size(), round_count))
		_role_draw(impostors.duplicate(), ENEMY_JOBS, round_count)
	_assign_routes(bag)
	if expanded:
		_assign_routes(impostors)
	for id in impostors:
		strike_at[id] = now + BRIEF_MS + 18000
	sab_at = now + BRIEF_MS + 13000
	emergency_at = now + BRIEF_MS + 16000
	_phase("brief", BRIEF_MS)


func alive(id):
	return id in roster and id not in bound and not away.has(id)


func eligible():
	var ids = []
	for id in roster:
		if alive(id):
			ids.append(id)
	return ids


func close_to(id, victim):
	return (
		id != victim
		and room.net.scope.in_front(room, id, victim)
		and mode.clear_path(room.position_of(id), room.position_of(victim), mode.DISCOVERY)
	)


func _view(id, now):
	var friends = impostors.duplicate() if id in impostors or phase == "end" else []
	var voting = phase in ["talk", "vote", "tally", "verdict"]
	var ids = eligible() if voting else []
	var is_out = id in bound or id in spectators
	var body_marks = {}
	if phase == "play" and not is_out:
		for victim in reports:
			if victim != concealed and close_to(id, victim):
				body_marks[victim] = room.position_of(victim)
	var puzzle = puzzles.get(id, [])
	var packet = {
		"phase": phase,
		"compact": compact,
		"left": maxi(0, deadline - now),
		"ready": ready.size(),
		"joined": roster.size(),
		"confirmed": id in ready,
		"friends": friends,
		"enemy": id in impostors,
		"out": is_out,
		"jobs": [current_site[id]] if current_site.has(id) else [],
		"tasks_left": jobs.get(id, []).size(),
		"done": done,
		"total": total,
		"puzzle": puzzle.slice(0, 2).duplicate(true),
		"strike": maxi(0, strike_at.get(id, 0) - now),
		"sab": maxi(0, sab_at - now),
		"fault": fault,
		"fail": maxi(0, fail_at - (meeting_at if voting else now)),
		"calls": id not in calls,
		"bell": maxi(0, emergency_at - now),
		"marks": body_marks,
		"eligible": ids,
		"votes": votes.size(),
		"voted": votes.get(id, -1) if phase == "vote" else -1,
		"brief": meeting_text,
		"result": result,
		"public_out": voted_out.duplicate(),
		"return_pos": reconnect_pos.get(id, null)
	}
	if contest:
		mode.arena.decorate(self, packet, id, now)
		return packet
	packet.large_map = expanded
	if spectators:
		packet.spectators = spectators.duplicate()
		packet.public_out.append_array(spectators)
	if id in spectators:
		packet.calls = false
	if id == room.me or room.net.updated39.has(id):
		packet.panel_turn = panel_turn
		if published_causes:
			packet.out_causes = published_causes.duplicate()
		if is_out and phase not in ["ready", "end"]:
			packet.global_view = true
		if phase == "play":
			var unlocked = []
			for other in published_causes:
				if other in bound and not away.has(other) and (other == room.me or room.net.updated39.has(other)):
					unlocked.append(other)
			unlocked.append_array(spectators)
			if unlocked:
				packet.live_targets = unlocked
		if returning_gear.has(id) and phase != "end":
			packet.restore_round = returning_gear[id]
	if phase != "end":
		packet.progress_known = announced >= 0
		packet.done = maxi(0, announced)
		if announced >= 0:
			packet.total = announced_total
	if phase == "tally":
		if id == room.me or room.net.updated35.has(id):
			packet.vote_counts = vote_counts.duplicate()
			packet.seats = tally_roster.duplicate()
			packet.eligible = tally_active.duplicate()
		else:
			# Older clients display their locked voting card until the verdict.
			packet.phase = "vote"
			packet.voted = 0
			packet.brief = "投票结束 · 正在计票"
	if phase == "play" and id in impostors and not is_out and friends.size() > 1:
		packet.ally_key = true
	if puzzle:
		packet.repair_left = maxi(0, puzzle[2] - now)
	if packet.tasks_left > 0:
		var site = packet.jobs[0]
		packet.bonus = {site: jobs[id][0]}
	if phase == "ready":
		packet.post_enabled = post_enabled
		packet.task_count = TASKS
		packet.discussion = discussion_seconds
		packet.voting = voting_seconds
		packet.roles_enabled = role_round
		packet.impostor_count = round_count
	if compact and (id in impostors or roles.get(id) == ENGINEER):
		packet.vent_left = maxi(0, vent_at.get(id, 0) - now)
	# Never send the role table, unrevealed reports or another player's skill state.
	if roles.has(id):
		packet.job_name = roles[id]
		match roles[id]:
			KNOT:
				packet.skill_spent = ward_target != 0
				packet.skill_left = maxi(0, ward_until - now)
	_show_roles(packet, id, now)
	if phase == "end":
		packet.champions = champions.duplicate()
		packet.scored = scored.duplicate()
		packet.scores = scores()
		packet.wolves_won = wolves_won
		if mode.post.enabled:
			mode.post.decorate(self, packet, id)
	return packet


var views = preload("res://multiplayer/network/wire.gd").new()


func publish():
	if not phase:
		return
	if phase == "end" and mode.post.enabled and mode.post.pending(self).is_empty():
		_stop("在线胜方已全部同意，已返回自由房间")
		return
	dirty = false
	var now = Time.get_ticks_msec()
	for id in roster + spectators:
		if away.has(id):
			continue
		var packet = _view(id, now)
		returning_gear.erase(id)
		reconnect_pos.erase(id)
		if id == room.me:
			mode.adopt(epoch, packet)
		elif room.net.efficient.has(id):
			views.transmit(room, id, epoch, packet, now)
		else:
			room.send(id, ["shadow21", epoch, "view", packet])


func _end(text, wolves = false):
	if phase == "end":
		return
	arriving.clear()
	_unmask()
	_reveal()
	result = text
	wolves_won = wolves
	if not contest:
		# Settle exactly once, before the exhibition frees winners or dresses losers.
		for id in roster:
			if (id in impostors) != wolves:
				continue
			champions.append(id)
			if id in bound or away.has(id):
				continue
			var ticket = tokens.get(id, "host" if id == room.me else "")
			if not ticket:
				continue
			scored.append(id)
			room.net.wolf_scores[ticket] = room.net.wolf_scores.get(ticket, 0) + 1
	if not contest and wolves:
		# Finish the losing crew before the first public results snapshot.
		for id in roster:
			if id not in impostors:
				_bind(id, true, true, "")
	puzzles.clear()
	if not contest and post_enabled:
		mode.post.begin(self, wolves)
		_phase("end")
	else:
		_phase("end", 7800)


func _stop(text):
	for id in room.peers:
		room.send(id, ["shadow21", epoch, "stop", text])
	mode.leave(text)
	var fresh = load("res://multiplayer/deception/council.gd").new()
	fresh.setup(mode)
	fresh.epoch = epoch
	fresh.discussion_seconds = discussion_seconds
	fresh.voting_seconds = voting_seconds
	fresh.preferred_count = preferred_count
	mode.server = fresh
	# Send the normal lobby policies after the stop frame, only to players
	# whose original join handshake took place inside this round.
	for id in lobby_sync:
		if room.peers.has(id):
			room.player_joined(id)


func _win():
	if phase in ["ready", "end", ""]:
		return
	if contest:
		mode.arena.win(self)
		return
	var bad = 0
	var good = 0
	for id in roster:
		if id in bound:
			continue
		if id in impostors:
			bad += 1
		else:
			good += 1
	if bad == 0:
		_end("队员胜利 · 绑匪全部出局")
	elif bad >= good:
		_end("绑匪胜利 · 人数达到平局", true)
	elif done >= total:
		_end("队员胜利 · 已修复所有设施")


func _bind(id, reported, sealed_vote = false, cause = "被捆绑出局"):
	if id not in roster or id in bound or (away.has(id) and not sealed_vote):
		return
	if id in masked or id in masked.values():
		_unmask()
	bound.append(id)
	if not contest and cause != "":
		causes[id] = cause
	puzzles.erase(id)
	if reported:
		voted_out.append(id)
	else:
		reports[id] = room.position_of(id)
	dirty = true


func _meeting(text, now):
	voted_identity = ""
	vote_counts.clear()
	tally_roster.clear()
	tally_active.clear()
	_unmask()
	puzzles.clear()
	votes.clear()
	for id in reports:
		if id != concealed and id not in voted_out:
			voted_out.append(id)
	reports.clear()
	if bell_pending and bell_pending[1] != concealed:
		bell_pending.clear()
	if concealed and room.states.has(concealed):
		reports[concealed] = room.position_of(concealed)
	meeting_text = text
	meeting_at = now
	if discussion_seconds == 0:
		_phase("vote", voting_seconds * 1000)
	else:
		_phase("talk", discussion_seconds * 1000)


func _judge(id, target):
	if roles.get(id) != JUDGE or judge_spent or not alive(id) or id in votes:
		return
	if id == target or not alive(target) or not jobs.has(id) or judge_done < 2:
		return
	judge_spent = true
	var hit = target in impostors
	var out = target if hit else id
	_bind(out, true, false, "裁决出局")
	meeting_text = ("裁决正确 · " if hit else "裁决错误 · 法官 ") + room.nickname(out) + " 出局"
	_phase("verdict", 4300)


func _identity(id):
	var camp = "绑匪" if id in impostors else "队员"
	return roles.get(id, "普通" + camp)


func _count():
	if phase != "vote":
		return
	# Freeze totals for all seats before the reveal. Keep individual votes
	# on the host. Even the spy never receives another player's selection.
	tally_roster = roster.duplicate()
	tally_active = eligible()
	vote_counts.clear()
	vote_counts[0] = 0
	vote_counts[-1] = 0
	for id in tally_active:
		var v = votes.get(id, -1)
		if v != 0 and v not in tally_active:
			v = -1
		vote_counts[v] = vote_counts.get(v, 0) + 1
	tally_high = 0
	tally_target = 0
	tally_tied = false
	for id in vote_counts:
		if id == -1 or vote_counts[id] <= 0:
			continue
		if vote_counts[id] > tally_high:
			tally_target = id
			tally_high = vote_counts[id]
			tally_tied = false
		elif vote_counts[id] == tally_high:
			tally_tied = true
	_phase("tally", 5000 if tally_roster.size() <= 8 else 6500)


func _verdict():
	if phase != "tally":
		return
	votes.clear()
	if tally_tied or tally_target == 0:
		meeting_text = "平票，无人出局" if tally_tied else "本轮无人出局"
	else:
		_bind(tally_target, true, true, "投票出局")
		var camp = "绑匪" if tally_target in impostors else "队员"
		voted_identity = room.nickname(tally_target) + "  ·  " + camp + "  ·  " + _identity(tally_target)
		meeting_text = "%s 获 %d 票，转为爬行" % [room.nickname(tally_target), tally_high]
	_phase("verdict", 4300)


func _resume(now):
	# The verdict has closed. A hidden victim is absent from voted_out and
	# stays private until a later meeting has actually made them public.
	panel_turn += 1
	for id in voted_out:
		if id != concealed and causes.has(id):
			published_causes[id] = causes[id]
	tied_this_round.clear()
	finding = ""
	case_rooms.clear()
	incident_id = 0
	clue = ""
	var pause = now - meeting_at
	if fault > 0:
		fail_at += pause
	sab_at += pause
	for id in strike_at:
		strike_at[id] = maxi(strike_at[id] + pause, now + 15000)
	emergency_at = now + 20000
	meeting_at = 0
	_phase("play")
	_win()
	if phase == "play":
		_transfer_public_work()


# Called only after the result card has finished. Neither a binding, a private
# discovery nor the vote tally itself should change another player's queue.
func _transfer_public_work():
	if contest:
		return
	announced_work.append_array(departed_work)
	departed_work.clear()
	for id in voted_out:
		if id in impostors or id not in bound or not jobs.get(id, []):
			continue
		announced_work.append_array(jobs[id])
		jobs[id].clear()
		current_site.erase(id)
		previous_site.erase(id)
		puzzles.erase(id)
	_deal_transfers()


func _deal_transfers():
	if not announced_work:
		return
	var crew = eligible().filter(func(id): return id not in impostors and jobs.has(id))
	if not crew:
		return  # Reconnect grace. No one else may consume these jobs.
	var pool = []
	while announced_work:
		if not pool:
			pool = crew.duplicate()
		var id = _pick(pool)
		var kind = _pick(announced_work)
		# Older clients only have nine games. Keep each task worth one credit.
		if kind >= 9 and id != room.me and not room.net.efficient.has(id):
			kind = kind % 9
		if jobs[id].is_empty():
			current_site[id] = _next_site(id, previous_site.get(id, 0))
		jobs[id].append(kind)
	dirty = true


func _station(id, index):
	return (
		index >= 0
		and index < mode.map.points.size()
		and room.states.has(id)
		and mode.map.near(index, room.position_of(id))
	)


func _puzzle(id, index, now):
	if not _station(id, index) or (id in impostors and (index < 3 or not expanded)):
		return
	if index == 1 and fault == 1 and id in bound:
		room.action_note(id, "已出局，无法抢修电力")
		return
	if index != fault and (jobs.get(id, []).is_empty() or current_site.get(id) != index):
		return
	var seq = []
	for i in 4 if index == fault else 3:
		seq.append(rng.randi_range(1, 3))
	puzzles[id] = [index, seq, now + 20000, index == fault]
	dirty = true


func _press(id, key, now):
	if not puzzles.has(id):
		return
	var p = puzzles[id]
	if p[3] and p[0] == 1 and id in bound:
		puzzles.erase(id)
		dirty = true
		return
	if not _station(id, p[0]) or now > p[2] or p[1][0] != key:
		puzzles.erase(id)
		room.action_note(id, "校准中断，靠近设施重新操作")
		dirty = true
		return
	p[1].pop_front()
	dirty = true
	if not p[1].is_empty():
		return
	puzzles.erase(id)
	if p[3]:
		if fault != p[0]:
			return
		_repair(now)
		room.room_note("故障已排除")
	elif not jobs[id].is_empty() and p[0] == current_site.get(id):
		jobs[id].pop_front()
		if jobs[id]:
			current_site[id] = _next_site(id, p[0])
		else:
			previous_site[id] = p[0]
			current_site.erase(id)
		if id in impostors:
			var saved = _reduce_skill(id, now)
			room.action_note(id, "职业冷却缩短 %.1f 秒" % (saved * .001) if saved else "任务完成 · 当前没有可缩短的职业冷却")
			return
		done += 1
		if roles.get(id) == JUDGE:
			judge_done += 1
		var hint = "前往" + mode.map.labels[current_site[id]].get_slice("·", 0) if jobs[id] else "个人任务已完成"
		room.action_note(id, hint)
		_win()


func _repair(now):
	fault = -1
	fail_at = 0
	sab_at = now + SAB_MS
	for id in puzzles.keys():
		if puzzles[id][3]:
			puzzles.erase(id)
	dirty = true


func _reduce_skill(id, now):
	var name_ = roles.get(id, "")
	var old = 0
	var floor_ = now
	if name_ == MASK:
		old = mask_ready
		floor_ = maxi(now, mask_ends)
	elif name_ == COVER:
		old = cover_ready
		floor_ = maxi(now, cover_end)
	if old <= floor_:
		return 0
	var reduced = maxi(floor_, old - 5000)
	if name_ == MASK:
		mask_ready = reduced
	elif name_ == COVER:
		cover_ready = reduced
	return old - reduced


# Validate both the client-selected target and the live authoritative positions.
# Only a successful direct rope action is evidence, never a vote or a blocked hit.
func _within(id, x, reach):
	if id == x or not alive(x) or not room.net.scope.in_front(room, id, x):
		return false
	return mode.clear_path(room.position_of(id), room.position_of(x), reach)


func _direct_bind(id, x, now, sheriff = false):
	if x == ward_target and now < ward_until:
		ward_until = 0
		room.action_note(id, "护结挡下了这次捆绑" + ("，制裁次数保留" if sheriff else ""))
		room.action_note(x, "护结替你挡下了一次捆绑")
		dirty = true
		return
	_record_scene(x)
	_bind(x, false)
	tied_this_round[id] = true
	if sheriff:
		spent[id] = true
		if x not in impostors:
			_bind(id, false)
	elif roles.get(id) == COVER:
		_cover(x, now)
	if roles.get(x) == BELL:
		bell_pending = [id, x, now + AUTO_REPORT_MS]
	if id == room.me:
		mode.strike_sound()
	else:
		room.send(id, ["shadow21", epoch, "strike_sound", 0])
	_win()


func _ring(now):
	if not bell_pending or now < bell_pending[2] or bell_pending[1] == concealed:
		return
	var reporter = bell_pending[0]
	var victim = bell_pending[1]
	bell_pending.clear()
	if not reports.has(victim):
		return
	_meeting(room.nickname(reporter) + " 自动报告了 " + room.nickname(victim) + " 被捆住了", now)


func _skill(id, x, now):
	if not alive(id) or puzzles.has(id):
		return
	match roles.get(id, ""):
		DETECTIVE:
			if spent.has(id) or not _within(id, x, mode.map.STEP * 2.):
				return
			spent[id] = true
			var seen = masked.get(x, x)
			finding = room.nickname(seen) + (" 本轮捆过人" if tied_this_round.has(x) else " 本轮没捆过人")
			room.action_note(id, "查验结果 · " + finding)
		SHERIFF:
			if spent.has(id) or not _within(id, x, 42.):
				return
			_direct_bind(id, x, now, true)
			return
		KNOT:
			if ward_target or not _within(id, x, 42.):
				return
			ward_target = x
			ward_until = now + GUARD_MS
			room.action_note(id, "已保护 " + room.nickname(x) + "，15 秒内可挡一次捆绑")
			room.action_note(x, "受护结保护，15 秒内可挡一次捆绑")
		MASK:
			if now < mask_ready or x in impostors or not alive(x):
				return
			masked[id] = x
			mask_ends = now + 15000
			mask_ready = now + 40000
		_:
			return
	dirty = true


func _vent(id, destination, now):
	if (
		not compact
		or (id not in impostors and roles.get(id) != ENGINEER)
		or not alive(id)
		or puzzles.has(id)
		or now < vent_at.get(id, 0)
	):
		return
	# The client supplies only an exit. Derive the actual entry from its last
	# position and allow a single hop in the current floor's adjacency list.
	var source = mode.map.vent_near(room.position_of(id))
	if source < 0 or destination == source or destination not in mode.map.vent_exits(source):
		return
	var at = mode.map.vent_position(destination)
	room.states[id][0] = at.x
	room.states[id][1] = at.y
	vent_at[id] = now + (30000 if roles.get(id) == ENGINEER else VENT_MS)
	if id == room.me:
		mode.arrive(destination)
	else:
		room.send(id, ["shadow21", epoch, "land", destination])
	dirty = true


func command(id, round_id, op, x):
	if round_id != epoch or not phase or away.has(id) or not op is String or not x is int:
		return
	if id not in roster and not (id in spectators and phase == "end" and op == "after_leave"):
		return
	var now = Time.get_ticks_msec()
	if phase == "end" and mode.post.enabled:
		mode.post.command(self, id, op, x, now)
		return
	if op == "abort" and id == 1:
		_stop("房主已结束本局")
		return
	if deadline and now >= deadline:
		return
	if phase == "ready":
		if op == "decline":
			_stop(room.nickname(id) + " 未参加，已取消本局")
			return
		if op == "ready" and id not in ready:
			ready.append(id)
			dirty = true
			if ready.size() == roster.size():
				_deal(now)
		return
	if contest:
		return
	if phase in ["talk", "vote"] and op == "inspect":
		_inspect(id, x)
		return
	if phase == "vote":
		if op == "judge":
			_judge(id, x)
		elif op == "vote" and alive(id) and not votes.has(id) and (x == 0 or alive(x)):
			votes[id] = x
			dirty = true
		return
	if phase != "play" or not room.states.has(id):
		return
	if fault > 0 and now >= fail_at:
		return
	# Ordered TCP can deliver a complete keypad sequence in the same frame.
	# The finite host puzzle itself bounds the number of accepted inputs.
	if op not in ["tap", "cancel"]:
		if now < rate.get(id, 0):
			return
		rate[id] = now + 45
	if op == "cancel" and puzzles.has(id):
		puzzles.erase(id)
		dirty = true
	elif op == "skill":
		_skill(id, x, now)
	elif op == "vent":
		_vent(id, x, now)
	elif op == "use" and not puzzles.has(id) and x > 0:
		_puzzle(id, x, now)
	elif op == "tap":
		_press(id, x, now)
	elif (
		op == "sab"
		and id in impostors
		and fault < 0
		and now >= sab_at
		and not puzzles.has(id)
		and (x == 1 or (x == 2 and _station(id, 2)))
	):
		fault = x
		fail_at = now + (DARK_MS if x == 1 else CORE_MS[room.net.rules[3]])
		for other in puzzles.keys():
			if puzzles[other][0] == x:
				puzzles.erase(other)
		dirty = true
	elif (
		op in ["strike", "bind_ally"]
		and id != x
		and alive(id)
		and id in impostors
		and alive(x)
		and now >= strike_at.get(id, 0)
	):
		# Never let a normal strike bind a partner, even from an older client.
		if (op == "bind_ally") != (x in impostors):
			return
		if not _within(id, x, 42.):
			return
		strike_at[id] = now + BIND_MS
		_direct_bind(id, x, now)
	elif (
		op == "report"
		and alive(id)
		and x != concealed
		and reports.has(x)
		and room.states.has(x)
		and close_to(id, x)
	):
		_meeting(room.nickname(id) + " 发现了 " + room.nickname(x) + " 被捆住了", now)
	elif op == "bell" and alive(id) and id not in calls and now >= emergency_at and _station(id, 0) and fault < 0:
		calls.append(id)
		_meeting(room.nickname(id) + " 召集紧急会议", now)


func _round_inventory(id):
	if not room.states.has(id) or not watching(id):
		return []
	var state = room.states[id]
	if state[5] != 2 or not state[3]:
		return []
	return [state[4].duplicate(true), state[10].duplicate(true), state[6]]


func left(id):
	if not phase:
		return
	lobby_sync.erase(id)
	views.last.erase(id)
	arriving.erase(id)
	returning_gear.erase(id)
	if id in spectators:
		var ticket = room.net.secrets.get(id, "")
		if ticket and phase != "end" and room.states.has(id):
			if spectator_cache.size() >= 16:
				spectator_cache.erase(spectator_cache.keys()[0])
			spectator_cache[ticket] = [Time.get_ticks_msec() + GRACE, room.position_of(id), _round_inventory(id)]
		spectators.erase(id)
		if mode.post.enabled:
			mode.post.targets.erase(id)
			mode.post.withdrawn.erase(id)
		reconnect_pos.erase(id)
		dirty = true
		return
	if id not in roster:
		return
	if not contest and published_causes.has(id) and phase != "end":
		var inventory = _round_inventory(id)
		if inventory:
			returning_gear[id] = inventory
	if phase == "ready":
		_stop("准备期间有人离开，本局已取消")
		return
	if id in masked or id in masked.values():
		_unmask()
	away[id] = Time.get_ticks_msec() + GRACE
	if room.states.has(id):
		reconnect_pos[id] = room.position_of(id)
	puzzles.erase(id)
	dirty = true


func allow_ticket(ticket):
	var id = tokens.find_key(ticket)
	return id != null and away.has(id) and Time.get_ticks_msec() < away[id]


func rejoined(id):
	views.last.erase(id)
	if not contest:
		lobby_sync[id] = true
	if not away.has(id):
		if not accepts_spectators() or id in roster or id in spectators:
			return
		spectators.append(id)
		arriving[id] = true
		var ticket = room.net.secrets.get(id, "")
		var previous = spectator_cache.get(ticket, [])
		if previous and previous[0] > Time.get_ticks_msec():
			reconnect_pos[id] = previous[1]
			if previous[2]:
				returning_gear[id] = previous[2]
		spectator_cache.erase(ticket)
		dirty = true
		return
	if tokens.get(id, "") != room.net.secrets.get(id):
		return
	away.erase(id)
	if not contest and id in bound and phase != "end":
		arriving[id] = true
	if phase == "play" and announced_work:
		_deal_transfers()
	dirty = true


func tick(now):
	if not phase:
		return
	if concealed and now >= cover_end:
		_reveal()
	if phase == "end" and mode.post.enabled:
		if dirty:
			if mode.post.pending(self).is_empty():
				_stop("胜方已全部同意，已返回自由房间")
			else:
				publish()
		return
	if phase not in ["end", "tally"]:
		for id in away.keys():
			if now < away[id]:
				continue
			roster.erase(id)
			away.erase(id)
			returning_gear.erase(id)
			arriving.erase(id)
			# A released seat may later belong to a spectator. Never transfer the
			# former player's role, team, incident history or expulsion reason.
			if not contest:
				roles.erase(id)
				causes.erase(id)
				published_causes.erase(id)
				voted_out.erase(id)
				strike_at.erase(id)
				vent_at.erase(id)
				tied_this_round.erase(id)
				spent.erase(id)
				case_rooms.erase(id)
				if incident_id == id:
					incident_id = 0
				if concealed == id:
					_reveal()
				if ward_target == id:
					ward_until = 0
				if bell_pending and id in bell_pending.slice(0, 2):
					bell_pending.clear()
			tokens.erase(id)
			reports.erase(id)
			reconnect_pos.erase(id)
			votes.erase(id)
			if jobs.has(id):
				if id not in impostors:
					if id in bound and not contest:
						departed_work.append_array(jobs[id])
					else:
						total -= jobs[id].size()
				jobs.erase(id)
				current_site.erase(id)
				previous_site.erase(id)
			if not contest:
				# Preserve the old team until task accounting above is complete.
				impostors.erase(id)
				bound.erase(id)
			dirty = true
			_win()
			if phase == "end":
				break
	if contest and phase == "play":
		mode.arena.server_tick(self, now)
		if dirty:
			publish()
		return
	if phase == "play":
		if masked and now >= mask_ends:
			_unmask()
		if fault > 0 and now >= fail_at:
			if fault == 2:
				_end("绑匪胜利 · 主控设施失效", true)
			else:
				_repair(now)
		if phase == "play" and bell_pending:
			_ring(now)
		for id in puzzles.keys():
			if now > puzzles[id][2] or not _station(id, puzzles[id][0]):
				puzzles.erase(id)
				dirty = true
	elif deadline and now >= deadline:
		match phase:
			"ready":
				_stop("准备超时，已取消本局")
				return
			"brief":
				_phase("play", 0)
			"talk":
				_phase("vote", voting_seconds * 1000)
			"vote":
				_count()
			"tally":
				_verdict()
			"verdict":
				_resume(now)
			"end":
				_stop("本局已结束，已恢复自由房间")
				return
	if phase == "vote" and eligible().all(func(id): return votes.has(id)):
		_count()
	if dirty:
		publish()
