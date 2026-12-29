extends RefCounted
## The men somebody has hired: they take orders, walk, watch, shoot, call out what they see, fall and get up again.
## Their eyes add to the sight of the player they belong to, and of nobody else, unless the scenario shares them with all (`eyes`).
## What they see they say as well, and it shows roughly where.
## An order is spoken. Near by it is quiet, far away it has to be shouted, and too far off nobody hears it.

const EAR := 3.0  ## m, what somebody notices all around
const ORDERS := ["come", "hold", "watch", "fire", "hold_fire", "attack", "help"]
const SPOKEN := 12.0  ## m that an order carries without a shout
const SHOUTED := 40.0
const HELPS_FROM := 12.0  ## m from which he runs to a player who is held, whatever he was told. Half of it if he was told to stay
const SAID := {"get_out": "come", "attack": "fire", "help": "player_down"}  ## what he answers with, where there are no lines of its own
const APART := 1.8  ## m between two who were sent to the same place
const TRIES := [1.2, 1.8, 2.6, 3.4]  ## m around it, where a place beside is in a wall


var w
var barks  ## barks.gd
var hiring  ## hiring.gd
var kinds := {}  ## data: sniper, gunner, rifleman
var men := {}  ## data: id -> {kind, ...}
## man -> {order, at, run: null (as he likes), true or false, target, look, fire, health, is: "up" | "down" | "dead", left, rounds, next, seen, called, still, lost}
var m := {}
var _lines := {}  ## see _lined_up
var taken := Callable()  ## (man) -> bool: somebody else leads his steps at the moment (morale.gd)
var gear = null  ## gear.gd: what they carry. Without it a man has so many rounds and nothing else
var bruised_aim := 1.0  ## times how well he aims with a black eye
## Whom a man's eyes serve, as the scene says: "owner" (only the player he belongs to), "everyone", or for single men {man: ...}.
var sight: Variant = "owner"


func setup(world, barks_, hiring_, kinds_: Dictionary, men_: Dictionary, saved := {}) -> void:
	w = world
	barks = barks_
	hiring = hiring_
	kinds = kinds_
	men = men_
	if not saved.is_empty():
		m = saved


func kind(man: String) -> Dictionary:
	return gear.kind(man) if gear != null and gear.m.has(man) else kinds[men[man].kind]


func leader(man: String) -> String:
	return str(hiring.m.hired.get(man, ""))


## He has been paid and goes with his player.
func join(man: String) -> void:
	m[man] = fresh(man)
	if gear != null:
		gear.begin(man)
	barks.say(man, "hired")


func fresh(man: String) -> Dictionary:
	return {"order": "come", "at": w.at(man), "run": null, "target": "", "helps": 0.0, "look": 0.0, "fire": true, "health": 100.0, "is": "up", "left": 0.0,
		"rounds": int(kinds[men[man].kind].rounds), "next": 0.0, "seen": {}, "called": {}, "still": 0.0, "lost": 0.0, "quiet": w.time, "react": 0.0}


## A new leader. He stays with what he was told until he hears something else, except that he comes along.
func handed(man: String) -> void:
	if m.has(man) and m[man].order == "come":
		m[man].at = w.at(man)
		barks.answer(man, "come")


## Whoever leads them is far away or gone: they stay where they are until somebody comes for them.
func wait(man: String) -> void:
	if m.has(man) and m[man].is == "up" and not w.rides(man):
		m[man].order = "hold"
		m[man].at = w.at(man)
		m[man].target = ""
		m[man].run = null


## A place for each of these who are sent to one spot: the first one gets the spot, the others stand beside and behind, and
## whoever is on the left now stays on the left. id -> place, all of them in reach of the spot without a wall between.
func places(who: Array, to: Vector2) -> Dictionary:
	if who.is_empty():
		return {}
	var out := {who[0]: to}
	var others := who.slice(1)
	if others.is_empty():
		return out
	var middle := Vector2.ZERO
	for id in who:
		middle += w.at(id) / who.size()
	var ahead: Vector2 = (to - middle).normalized() if to.distance_to(middle) > 0.5 else Vector2.from_angle(w.look(who[0]))
	var right := ahead.rotated(PI / 2.0)
	var free := []
	for i in others.size():
		var row := (i + 2) / 4  # two beside the first one, then four in each row behind
		var n := i if row == 0 else (i + 2) % 4
		var side: float = [-1.0, 1.0][n] if row == 0 else [-0.5, 0.5, -1.5, 1.5][n]
		free.append(Vector2(side, -row) * APART)
	free.sort_custom(func(a, b): return a.x < b.x or a.x == b.x and a.y > b.y)
	others.sort_custom(func(a, b): return (w.at(a) - middle).dot(right) < (w.at(b) - middle).dot(right))
	for i in others.size():
		out[others[i]] = _free_place(to, to + right * free[i].x + ahead * free[i].y, out.values())
	return out


func _free_place(to: Vector2, wished: Vector2, taken: Array) -> Vector2:
	var fits := func(p: Vector2) -> bool:
		return taken.all(func(q): return q.distance_to(p) > 1.0) and w.way_free(to, p) and w.nearest_free(p) == p
	if fits.call(wished):
		return wished
	var best := to
	var least := INF
	for far in TRIES:
		for i in 12:
			var p: Vector2 = to + Vector2.from_angle(i * TAU / 12.0) * far
			if p.distance_to(wished) < least and fits.call(p):
				best = p
				least = p.distance_to(wished)
	return best


## Gives an order to some of one's own men. Gives back who heard it. `to`: a place, or {man: place}. `target`: whom to attack or to
## help. `run`: null leaves it to them.
func order(hero: String, who: Array, what: String, to: Variant = Vector2.INF, target := "", run: Variant = null) -> Array:
	if what == "eyes":		# shown with a hand, again and again while it is held: no word, and what they do goes on
		var see := who.filter(func(id): return m.has(id) and leader(id) == hero and m[id].is == "up")
		for id in see:
			m[id].eyes = (to - w.at(id)).angle()
			m[id].eyes_until = w.time + 0.6
		return see
	if what not in ORDERS or not w.can_speak(hero) or (what == "watch" and not to.is_finite()):
		return []
	var heard := []
	var farthest := 0.0
	for man in who:
		if m.has(man) and leader(man) == hero and m[man].is == "up" and w.at(hero).distance_to(w.at(man)) <= SHOUTED:
			heard.append(man)
			farthest = maxf(farthest, w.at(hero).distance_to(w.at(man)))
	if heard.is_empty():
		w.tell("not_heard", {"by": hero})
		return []
	w.noise(w.at(hero), 4.0 if farthest <= SPOKEN else 24.0, "voice", hero)
	heard.sort_custom(func(a, b): return w.at(hero).distance_squared_to(w.at(a)) < w.at(hero).distance_squared_to(w.at(b)))
	var i := 0
	for man in heard:
		var now: Dictionary = m[man]
		now.quiet = w.time
		now.react = w.time + 0.3 + 0.4 * w.roll()
		match what:
			"fire", "hold_fire":
				now.fire = what == "fire"
			"hold":
				now.order = "hold"
				now.at = to.get(man, w.at(man)) if to is Dictionary else _beside(to, i) if to.is_finite() else w.at(man)
				now.run = run
				now.lost = 0.0
				now.goes_until = w.time + 4.0
			"attack", "help":
				now.order = what
				now.target = target
				now.lies = what == "attack" and target != "" and w.is_body(target)
				now.at = w.at(target) if target != "" else to.get(man, w.at(man)) if to is Dictionary else to if to.is_finite() else w.at(man)
				now.run = run
				now.lost = 0.0
				now.helps = 0.0
				now.sighted = w.time
			"watch":
				if now.order != "hold":
					now.at = w.at(man)
				now.order = "hold"
				now.look = (to - now.at).angle()
				now.watch = true
			_:
				now.order = "come" if what == "get_out" else what
				now.goes_until = w.time + 4.0
		if what != "watch" and what not in ["fire", "hold_fire"]:
			now.watch = false
		# Only the nearest one answers for all. The others nod.
		if i == 0:
			# sent away, he doesn't say that he stays
			barks.answer(man, "watch" if what == "hold" and w.at(man).distance_to(now.at) > 4.0 else SAID.get(what, what), "say" if now.fire else "whisper")
		else:
			w.tell("nod", {"who": man})
		i += 1
	return heard


func hurt(man: String, damage: float) -> void:
	if not m.has(man) or m[man].is != "up":
		return
	m[man].health -= damage
	if m[man].health > 0.0:
		if damage >= 8.0:
			barks.say(man, "hurt", "say", {"rest": 15.0})
		return
	m[man].health = 0.0
	m[man].is = "down"
	m[man].left = float(kind(man).bleeds)
	m[man].treated = 0.0
	w.stop(man)
	w.tell("man_down", {"who": man})
	barks.say(man, "down", "shout")


## Triage: a player kneels beside him and works on him, with something to do it with. `has` says whether the player has the
## material, which is used up only when it has worked. The time he has left stands still meanwhile, so that whoever comes in the
## last moment isn't too late. Gives back "", "no_material", "too_far", "treating" or "up".
func triage(hero: String, man: String, has: bool, dt: float) -> String:
	if not m.has(man) or m[man].is != "down" or not w.is_up(hero):
		return ""
	if w.at(hero).distance_to(w.at(man)) > 2.2:
		return "too_far"
	if not has:
		return "no_material"
	var now: Dictionary = m[man]
	now.treated += dt * (2.0 if _has_medic(hero, man) else 1.0)
	now.at_it = w.time
	if now.treated < float(kind(man).triage):
		return "treating"
	now.is = "up"
	now.health = 30.0
	now.order = "come"
	now.saved = int(now.get("saved", 0)) + 1
	w.tell("man_up", {"who": man, "by": hero})
	barks.say(man, "up")
	return "up"


## A medic among one's own people who stands by makes it half as long.
func _has_medic(hero: String, man: String) -> bool:
	return hiring.men_of(hero).any(func(id): return id != man and men[id].get("skill", "") == "medic" and m.has(id) and m[id].is == "up" and w.at(id).distance_to(w.at(man)) < 8.0)


## What he can shoot right now.
func loaded(man: String) -> int:
	return gear.loaded(man) if gear != null else int(m[man].rounds)


func tick(dt: float) -> void:
	for man in m:
		var now: Dictionary = m[man]
		if now.is == "dead":
			continue
		if now.is == "down":
			if w.time - float(now.get("at_it", -9.0)) < 0.3:
				continue
			now.treated = maxf(0.0, now.treated - dt * 0.5)  # what was begun and left comes undone again
			now.left -= dt
			if now.left <= 0.0:
				now.is = "dead"
				hiring.died(man)
				w.tell("man_dead", {"who": man})
			continue
		if w.rides(man):
			# he stays in as long as his player does, and as long as nobody sends him anywhere
			if now.order == "come" and w.sits_with(man, leader(man)) or not w.alight(man):
				continue
		_look_about(man, now)
		if taken.is_valid() and taken.call(man):
			continue
		if w.time >= float(now.react) and not (gear != null and gear.leads(man)):
			_walk(man, now, dt)
		_fight(man, now, dt)
		if now.fire and w.time - float(now.quiet) > 60.0 and not w.alarmed():
			now.quiet = w.time + 40.0 * w.roll()
			barks.say(man, "idle", "say", {"rest": 240.0})


## One man as a pair of eyes: {who, x, z, look, width: degrees, far: m, ear: m all around, owner, sight, can_see}.
func eye(man: String) -> Dictionary:
	var at: Vector2 = w.at(man)
	return {"who": man, "x": at.x, "z": at.y, "look": w.look(man), "width": float(kind(man).wide), "far": float(kind(man).sees), "ear": EAR,
		"owner": leader(man), "sight": sight.get(man, "owner") if sight is Dictionary else sight, "can_see": m[man].is == "up" and w.is_there(man)}


## The eyes that a player has besides those of their own person. What they see goes to this player's screen and to no other.
func eyes(hero: String) -> Array:
	return m.keys().map(eye).filter(func(e): return e.can_see and (e.owner == hero or e.sight == "everyone"))


## Whether a player sees this through one of their men.
func sees_for(hero: String, what: String) -> bool:
	return eyes(hero).any(func(e): return w.sees(e.who, e.look, what, e.far, e.width) or w.sees(e.who, e.look, what, e.ear, 360.0))


## One look around about four times a second, each man at a time of his own.
func _look_about(man: String, now: Dictionary) -> void:
	if w.time < float(now.get("looks_at", 0.0)):
		return
	now.looks_at = w.time + 0.2 + 0.1 * w.roll()
	var at: Vector2 = w.at(man)
	var hero := leader(man)
	var look: float = w.look(man)
	var seen := {}
	for foe in w.foes_near(at, float(kind(man).sees)):
		if w.sees(man, look, foe, float(kind(man).sees), float(kind(man).wide)) or w.sees(man, look, foe, EAR, 360.0):
			seen[foe] = now.seen.get(foe, w.time)
	var new := seen.keys().filter(func(f): return not now.seen.has(f))
	now.seen = seen
	if new.is_empty() or hero == "" or not w.is_up(hero):
		return
	now.quiet = w.time
	var from: Vector2 = w.at(hero)
	if at.distance_to(from) > (SHOUTED if now.fire else SPOKEN):
		return
	new.sort_custom(func(a, b): return w.at(a).distance_squared_to(from) < w.at(b).distance_squared_to(from))
	for foe in new:
		# Each one is called once for a while, by one man, and only if the player's own person
		# doesn't see it. They have it on the screen through his eyes then, and the call says where to look.
		if w.sees(hero, w.look(hero), foe, 32.0, 100.0) or w.time < float(_called(hero).get(foe, 0.0)):
			continue
		_called(hero)[foe] = w.time + 25.0
		var side := direction(from, w.look(hero), w.at(foe))
		if barks.say(man, side, "say" if now.fire else "whisper", {"rest": 3.0}):
			var far := from.distance_to(w.at(foe))
			w.tell("called", {"who": man, "to": hero, "side": side, "near": w.at(foe) + Vector2.from_angle(w.roll() * TAU) * (2.0 + far * 0.12)})
		break


func _called(hero: String) -> Dictionary:
	for man in m:
		if leader(man) == hero:
			return m[man].called
	return {}


## Where something lies for somebody who looks along `look`. The names are those of the lines.
static func direction(from: Vector2, look: float, to: Vector2) -> String:
	var off := rad_to_deg(angle_difference(look, (to - from).angle()))
	if absf(off) <= 45.0:
		return "ahead"
	if absf(off) >= 135.0:
		return "behind"
	return "right" if off > 0.0 else "left"


func _walk(man: String, now: Dictionary, dt: float) -> void:
	var at: Vector2 = w.at(man)
	var hero := leader(man)
	# One of them has hold of his player: that goes before any order. A shot could hit the wrong one, so he goes there and hits.
	var holder: String = _holder(man, now)
	if holder != "":
		barks.say(man, "player_down", "say", {"rest": 30.0})
		now.still = 0.0
		if at.distance_to(w.at(holder)) > 1.5:
			w.walk(man, w.at(holder), float(kind(man).runs))
		else:
			w.stop(man)
		return
	if now.order == "attack":
		_attack(man, now, dt)
		return
	# Whoever has one of them at his throat doesn't turn his back, unless he was just called away.
	if w.time > float(now.get("goes_until", 0.0)) and now.seen.keys().any(func(f): return w.is_foe(f) and w.at(f).distance_to(at) < 2.2):
		w.stop(man)
		return
	match now.order:
		"hold":
			_go_to(man, now, now.at, 1.0 if now.run == null else 0.4, dt)
			return
		"help":
			_help(man, now, now.target, dt)
			return
	if hero == "" or not w.is_there(hero):
		w.stop(man)
		return
	if w.board(man, hero):
		barks.say(man, "get_in", "say", {"rest": 60.0})
		return
	var to: Vector2 = w.at(hero)
	var far := at.distance_to(to)
	if not w.is_up(hero):
		# His player is down: he stands over them and keeps the others off.
		var near: Array = hiring.men_of(hero).filter(func(id): return m.has(id) and m[id].is == "up" and m[id].order in ["come", "help"])
		near.sort_custom(func(a, b): return w.at(a).distance_squared_to(to) < w.at(b).distance_squared_to(to))
		if w.needs_help(hero) and near.front() == man and not w.danger(to, 7.0):
			_help(man, now, hero, dt)
		elif far > 3.0:
			w.walk(man, to, float(kind(man).runs))
		else:
			w.stop(man)
			now.still += dt
		barks.say(man, "player_down", "say", {"rest": 30.0})
		return
	var place := _place_behind(man, hero)
	if far > 60.0 or not w.can_reach(man, place):
		now.lost += dt
		if now.lost > 6.0:
			w.stop(man)
			return
	else:
		now.lost = 0.0
	# He keeps the pace of his player, so that whoever creeps isn't given away by the men behind them.
	if at.distance_to(place) > (1.2 if now.get("goes", false) else 2.6):
		now.goes = true
		now.still = 0.0
		var pace: float = clampf(w.pace(hero), 0.9, float(kind(man).runs))
		if at.distance_to(place) > 9.0:
			pace = float(kind(man).runs) if now.fire else maxf(pace, float(kind(man).walks))
		elif at.distance_to(place) > 4.0:
			pace = minf(pace * 1.25 + 0.2, float(kind(man).runs))
		w.walk(man, place, pace)
	else:
		now.goes = false
		w.stop(man)
		now.still += dt


## Walks to a place and stays there. True once he is there, or as near as he gets.
func _go_to(man: String, now: Dictionary, to: Vector2, near: float, dt: float) -> bool:
	var far: float = w.at(man).distance_to(to)
	if far <= near or now.lost > 4.0:
		w.stop(man)
		now.still += dt
		return true
	now.still = 0.0
	if not w.can_reach(man, to):
		now.lost += dt
	var runs: bool = far > 8.0 if now.run == null else now.run
	w.walk(man, to, float(kind(man).runs if runs else kind(man).walks))
	return false


## One target: near enough for a shot, or for the butt if he was told not to shoot. A place: there, but he stands and fights as
## long as he has somebody in sight. Afterwards he stays where he is.
func _attack(man: String, now: Dictionary, dt: float) -> void:
	var at: Vector2 = w.at(man)
	var reach: float = float(kind(man).reach) * 0.7 if now.fire and (loaded(man) > 0 or gear != null and gear.spare(man) > 0) else 1.5
	if now.target == "":
		if now.seen.keys().any(func(f): return w.is_foe(f) and w.at(f).distance_to(at) < maxf(reach, 2.0)):
			w.stop(man)
			now.still += dt
		elif _go_to(man, now, now.at, 0.6, dt):
			_stay(now, at)
		return
	if now.seen.has(now.target):
		now.sighted = w.time
		now.at = w.at(now.target)
	if now.get("lies", false):
		if at.distance_to(now.at) > 1.5:
			now.still = 0.0
			if not w.can_reach(man, now.at):
				_stay(now, at)
			else:
				w.walk(man, now.at, float(kind(man).walks))
		else:
			w.stop(man)
		return
	if not w.is_foe(now.target) or w.time - float(now.get("sighted", 0.0)) > 6.0:
		w.stop(man)
		_stay(now, at)
	elif now.seen.has(now.target) and at.distance_to(now.at) < reach:
		if reach > 1.5 and at.distance_to(now.at) > 3.0 and not _clear_of_friends(man, at, now.at) and _step_aside(man, now, at):
			return
		w.stop(man)
		now.still += dt
	elif _go_to(man, now, now.at, 1.0, dt):
		_stay(now, at)


## A friend stands in the way of somebody who was sent to shoot: a few steps to one side, away from the nearer friend first.
func _step_aside(man: String, now: Dictionary, at: Vector2) -> bool:
	var across: Vector2 = (now.at - at).normalized().orthogonal()
	var least := INF
	for other in w.friends_near(at, at.distance_to(now.at)):
		var off: float = (w.at(other) - at).dot(across)
		if other != man and absf(off) < absf(least):
			least = off
	if least > 0.0:
		across = -across
	for far in [1.5, 3.0, 4.5]:
		for side in [1.0, -1.0]:
			var to: Vector2 = at + across * far * side
			if _clear_of_friends(man, to, now.at) and not w.wall_between(to, now.at) and w.way_free(at, to):
				now.still = 0.0
				w.walk(man, to, float(kind(man).walks))
				return true
	return false


func _stay(now: Dictionary, at: Vector2) -> void:
	now.order = "hold"
	now.target = ""
	now.at = at
	now.run = null


## Gets a player who is down onto their feet again. It takes him longer than a friend.
func _help(man: String, now: Dictionary, whom: String, dt: float) -> void:
	if not w.needs_help(whom):
		if now.order == "help":
			_stay(now, w.at(man))
		return
	if w.at(man).distance_to(w.at(whom)) > 1.4:
		now.helps = 0.0
		now.still = 0.0
		w.walk(man, w.at(whom), float(kind(man).runs))
		return
	w.stop(man)
	now.still += dt
	now.helps += dt
	if w.help(man, whom, now.helps):
		now.helps = 0.0
		now.order = "come"
		now.target = ""


## Men follow in a row of their own, not on the player's heels: two abreast in the open, one after the other where it is narrow.
func _place_behind(man: String, hero: String) -> Vector2:
	var mine: Array = _lined_up(hero).come
	var i := maxi(mine.find(man), 0)
	var back: float = w.heading(hero)
	var step := Vector2(-2.2 - 1.8 * (i / 2), (-1.3 if i % 2 == 0 else 1.3) if mine.size() > 1 else 0.0)
	if mine.size() > 6:		# four abreast, or the last ones would be half a street behind
		step = Vector2(-2.2 - 1.8 * (i / 4), [-1.2, 1.2, -3.4, 3.4][i % 4])
	var place: Vector2 = w.at(hero) + step.rotated(back)
	if not w.way_free(w.at(hero), place):
		place = w.trail(hero, 2.2 + (1.6 if mine.size() <= 6 else 0.9) * i)
	return place


## Who is on their feet with this player, and who of them comes along. Worked out once in a tick.
func _lined_up(hero: String) -> Dictionary:
	if _lines.get("at", -1.0) != w.time:
		_lines = {"at": w.time}
	if not _lines.has(hero):
		var up: Array = hiring.men_of(hero).filter(func(id): return m.has(id) and m[id].is == "up")
		_lines[hero] = {"up": up, "come": up.filter(func(id): return m[id].order == "come")}
	return _lines[hero]


## Men without a direction of their own look where the player doesn't, each to another side.
func _spread(man: String) -> float:
	var mine: Array = _lined_up(leader(man)).up
	var sides: Array = [[180], [110, -110], [90, 180, -90], [75, 145, -145, -75]][clampi(mine.size(), 1, 4) - 1]
	return w.look(leader(man)) + deg_to_rad(sides[maxi(mine.find(man), 0) % sides.size()])


func _beside(to: Vector2, i: int) -> Vector2:
	return to if i == 0 else w.nearest_free(to + Vector2.from_angle(i * TAU / 3.0) * 1.6)


## Who holds his player, if that is near enough to run there. Whoever was told to stay leaves his place only for a few steps.
func _holder(man: String, now: Dictionary) -> String:
	var hero := leader(man)
	if hero == "" or w.at(man).distance_to(w.at(hero)) > (HELPS_FROM if now.order == "come" else HELPS_FROM / 2.0):
		return ""
	return w.holder(hero, w.at(man))


func _fight(man: String, now: Dictionary, dt: float) -> void:
	var at: Vector2 = w.at(man)
	var own := kind(man)
	var best := _holder(man, now)
	if best != "":
		if at.distance_to(w.at(best)) < 1.9:
			_butt(man, now, best, dt)
		return
	if now.order == "attack" and now.get("lies", false) and at.distance_to(w.at(now.target)) < 1.9:
		if _butt(man, now, now.target, dt):		# once is enough to be sure
			_stay(now, at)
		return
	var best_worth := -INF
	for foe in now.seen:
		if not w.is_foe(foe):
			continue
		var far := at.distance_to(w.at(foe))
		# Whoever is close and coming counts most, then whoever is close to the player.
		var worth := -far + (15.0 if w.is_after(foe) else 0.0)
		if leader(man) != "" and w.at(foe).distance_to(w.at(leader(man))) < 6.0:
			worth += 20.0
		if foe == now.target:
			worth += 200.0
		if worth > best_worth:
			best = foe
			best_worth = worth
	if best == "":
		if w.time < float(now.get("eyes_until", -1.0)):
			w.turn(man, now.eyes, dt)
		elif now.get("watch", false):
			w.turn(man, now.look, dt)
		elif now.order == "come" and float(now.still) > 1.0 and leader(man) != "":
			w.turn(man, _spread(man), dt)
		return
	var to: Vector2 = w.at(best)
	var far := at.distance_to(to)
	if now.helps > 0.0 and far > 1.8:
		return
	if far < 1.8:
		# Too close for a shot. The butt is quiet and takes time, whatever he was told about shooting.
		_butt(man, now, best, dt)
		return
	if not now.fire or far > float(own.reach):
		if w.time < float(now.get("eyes_until", -1.0)):
			w.turn(man, now.eyes, dt)
		elif now.get("watch", false):
			w.turn(man, now.look, dt)
		return
	w.turn(man, (to - at).angle(), dt)
	if loaded(man) <= 0 or gear != null and gear.is_busy(man) or w.time < float(now.next) or float(now.still) < float(own.settles):
		return
	if absf(angle_difference(w.look(man), (to - at).angle())) > deg_to_rad(6.0) or not _clear_of_friends(man, at, to):
		return
	var burst := mini(int(own.burst), loaded(man))
	if gear != null:
		gear.fired(man, burst)
	else:
		now.rounds -= burst
	now.next = w.time + float(own.every)
	now.quiet = w.time
	w.noise(at, float(own.loud), "shot", man)
	var hits := 0
	for i in burst:
		if w.roll() < clampf(1.0 - far / (float(own.reach) * 1.25), 0.15, 0.95) * float(own.aim) * (bruised_aim if now.get("bruised", false) else 1.0):
			hits += 1
			w.hit(best, float(own.damage), man)
	w.shows(man, best, to, hits > 0, burst)
	if now.rounds <= int(own.rounds) / 6 and not now.get("told_low", false):
		now.told_low = true
		barks.say(man, "last_rounds")
	elif now.rounds > int(own.rounds) / 6:
		now.told_low = false


## True when he has just hit.
func _butt(man: String, now: Dictionary, foe: String, dt: float) -> bool:
	w.turn(man, (w.at(foe) - w.at(man)).angle(), dt)
	if w.time < float(now.next):
		return false
	now.next = w.time + 1.4
	w.noise(w.at(man), 6.0, "blow", man)
	w.hit(foe, float(kind(man).butt), man)
	return true


## Nobody shoots past a friend's ear.
func _clear_of_friends(man: String, from: Vector2, to: Vector2) -> bool:
	for other in w.friends_near(from, from.distance_to(to)):
		if other == man:
			continue
		var at: Vector2 = w.at(other)
		var on := Geometry2D.get_closest_point_to_segment(at, from, to)
		if on.distance_to(at) < 0.8 and on.distance_to(from) > 0.3:
			return false
	return true


## ---- Saving in the middle

## Everything to remember, as plain data.
func save() -> Dictionary:
	return {"m": m}.duplicate(true)


## Goes on from there, after `setup`. False, and nothing changed, if it makes no sense.
func load(data: Dictionary) -> bool:
	var all := data.duplicate(true)
	m = all.m
	return true
