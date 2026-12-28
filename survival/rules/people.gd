extends RefCounted
## Civilians: grown people with a day of their own, until something is wrong with it. They see and hear like everybody else.
## Fear rises with what they see and hear and sinks slowly when nothing happens. It decides everything:
##   calm      goes about the day, grumbles
##   uneasy    the same, quicker and shorter, looks round
##   afraid    fetches whoever belongs to them, goes for the car or walks out of town
##   panic     runs, screams (which is a noise), and not always the right way
## At first nobody knows what the infected are. They look like somebody who isn't well, and there are people who go and ask.
## Whoever has seen a bite or heard the screams knows.
## Somebody who was bitten falls sooner or later, and stands up again as one of the infected in the same clothes.

const MOODS := ["calm", "uneasy", "afraid", "panic"]
const SAME_AFTER := 12.0  ## s until somebody may say what another one just said

var w
var traffic  ## traffic.gd, or null where there are no cars
var d := {}  ## data/people.json
var _lately := {}  ## words -> when somebody last said them
var lines := {}  ## mood -> [[words, small]], and the same for single people under their id
var exits := []  ## names of places at which people are out of it
var known := false  ## whether people of this scene already know about the infected
var floor_ := 0.0  ## how uneasy everybody is by themselves in this scene
## Parts of the scene with an unease and words of their own: {name, at, reach, floor}. The first one that fits counts.
var zones := []
var silent := {}  ## names of zones in which nobody says a word any more
## id -> {fear, day: places to go to with the seconds there, i, wait, family, car, does, to, ...}
var m := {}
var _order := []
var _turn := 0
var _heroes := []  ## where the players are, once a tick


func setup(world, data: Dictionary, words := {}, leave_by := [], saved := {}) -> void:
	w = world
	d = data
	lines = words
	exits = leave_by
	if not saved.is_empty():
		m = saved


func add(id: String, more := {}) -> void:
	m[id] = {"fear": floor_, "day": [], "i": 0, "wait": 0.0, "family": "", "car": "", "does": "day", "health": float(d.health), "bitten": false,
		"thinks": w.roll(), "speaks": lerpf(d.speaks_every[0], d.speaks_every[1], w.roll()) * w.roll(), "froze": 0.0, "threat": Vector2.INF, "saw": {}, "in": "", "knows": known, "asks": "", "held": 0.0}.merged(more, true)
	_order = m.keys()


func zone(p: Vector2) -> Dictionary:
	for one in zones:
		if p.distance_to(Vector2(one.at[0], one.at[1])) <= one.reach:
			return one
	return {}


func mood(id: String) -> String:
	var fear: float = m[id].fear
	return "panic" if fear >= d.panic else ("afraid" if fear >= d.afraid else ("uneasy" if fear >= d.uneasy else "calm"))


func frighten(id: String, by: float, from := Vector2.INF) -> void:
	if not m.has(id):
		return
	var was := mood(id)
	m[id].fear = clampf(m[id].fear + by, floor_, 100.0)
	if m[id].fear >= d.panic:
		m[id].knows = true
	if from.is_finite():
		m[id].threat = from
	if mood(id) == "panic" and was != "panic":
		m[id].scream = 0.0
		if w.roll() < d.freezes:
			m[id].froze = w.time + lerpf(d.froze_for[0], d.froze_for[1], w.roll())


## Every noise of the world comes through here. What is near frightens more.
func hear(at: Vector2, reach: float, kind: String, by: String) -> void:
	var worth := float(d.fear_of.get(kind, d.fear_of.other))
	if worth <= 0.0:
		return
	for id in m:
		if id == by or m[id].does in ["dead", "gone"] or not (w.is_there(id) or m[id].in != ""):
			continue
		var far: float = (w.at(id) if m[id].in == "" else traffic.at(m[id].in)).distance_to(at) * (1.0 if m[id].in == "" else 1.5)
		if far <= reach:
			if kind == "scream" and far < reach * 0.7:
				m[id].knows = true
			if kind not in ["shot", "scream", "crash"]:  # a horn alone makes people uneasy, no more
				frighten(id, minf(worth * (1.0 - 0.6 * far / reach), maxf(0.0, d.afraid - 3.0 - m[id].fear)))
				continue
			frighten(id, worth * (1.0 - 0.6 * far / reach), at if kind in ["shot", "scream", "crash"] else Vector2.INF)


## One of the infected has hold of somebody.
func bite(id: String, damage: float, by := "") -> void:
	if not m.has(id) or m[id].does in ["dead", "gone"]:
		return
	var now: Dictionary = m[id]
	if not now.bitten:
		now.bitten = true
		now.falls_at = w.time + lerpf(d.bitten_lasts[0], d.bitten_lasts[1], w.roll())
		w.tell("bitten", {"who": id})
	now.health -= damage
	now.held = w.time + 0.5
	for other in w.people_near(w.at(id), 16.0) if w.is_there(id) else []:
		if m.has(other) and other != id and w.sees(other, w.look(other), id, 16.0, d.wide) and not m[other].saw.has("bite " + id):
			m[other].saw["bite " + id] = true
			m[other].knows = true
			frighten(other, d.fear_of.sees_bitten, w.at(id))
	frighten(id, 100.0, w.at(by) if by != "" and w.is_there(by) else Vector2.INF)
	if now.health <= 0.0:
		_fall(id)


func _fall(id: String) -> void:
	m[id].does = "dead"
	m[id].rises_at = w.time + lerpf(d.turns_after[0], d.turns_after[1], w.roll()) if m[id].bitten else INF
	w.fell(id)
	w.tell("fell", {"who": id})


## Hurt by something else than a bite, such as a car. Who dies of that stays dead.
func hurt(id: String, damage: float) -> void:
	if m.has(id) and m[id].does not in ["dead", "gone"]:
		m[id].health -= damage
		frighten(id, 40.0)
		if m[id].health <= 0.0:
			_fall(id)


## A player talks to somebody who is frightened. It helps a little, and it tells them where to go.
func calm(id: String, to := "") -> bool:
	if not m.has(id) or m[id].does in ["dead", "gone"] or m[id].fear < d.uneasy:
		return false
	m[id].fear = maxf(floor_, minf(m[id].fear, d.panic) - 25.0)
	m[id].froze = 0.0
	if to != "":
		m[id].sent = to
	return true


## Metres to the nearest player. Whoever is far from all of them rests: thinks seldom and says nothing.
func _far(p: Vector2) -> float:
	var best := INF
	for q in _heroes:
		best = minf(best, p.distance_squared_to(q))
	return sqrt(best)


func tick(dt: float) -> void:
	_heroes = w.heroes().map(func(hero): return w.at(hero))
	for id in m.keys():
		var now: Dictionary = m[id]
		if now.does == "dead":
			if w.time >= now.rises_at:
				now.does = "gone"
				w.rises(id, w.roll() < d.limps)
				w.tell("turned", {"who": id})
			continue
		if now.does == "gone":
			continue
		if now.bitten and w.time >= now.falls_at and now.in == "":
			_fall(id)
			continue
		now.fear = maxf(now.get("floor", floor_), now.fear - d.fades * dt * (0.3 if now.bitten else 1.0))
		if now.in != "":
			if not zones.is_empty():
				now.floor = zone(traffic.at(now.in)).get("floor", floor_)
			continue
		now.thinks -= dt
		if now.thinks <= 0.0:
			if not zones.is_empty():
				var here := zone(w.at(id))
				now.floor = here.get("floor", floor_)
				now.zone = here.get("name", "")
			now.thinks = 0.35 + 0.3 * w.roll()
			_look(id, now)
			_think(id, now)
			if now.does == "gone":
				continue
			now.rests = now.in == "" and not _heroes.is_empty() and mood(id) in ["calm", "uneasy"] and _far(w.at(id)) > d.rests
			if now.rests:
				now.thinks *= 4.0
		if now.get("rests", false):
			continue
		_speak(id, now, dt)


## What this one sees right now, and what it does to them.
func _look(id: String, now: Dictionary) -> void:
	var at: Vector2 = w.at(id)
	var nearest := INF
	for foe in w.foes_near(at, d.sees):
		if not w.sees(id, w.look(id), foe, d.sees, d.wide) and not w.sees(id, 0.0, foe, 4.0, 360.0):
			continue
		var far: float = at.distance_to(w.at(foe))
		if not now.knows:
			if not now.saw.has(foe):
				now.saw[foe] = true
				frighten(id, d.fear_of.stranger)
				if now.asks == "" and w.roll() < d.asks:
					now.asks = foe
			continue
		if far < nearest:
			nearest = far
			now.threat = w.at(foe)
		if not now.saw.has(foe):
			now.saw[foe] = true
			frighten(id, d.fear_of.foe_far)
	if nearest < 5.0:
		now.fear = maxf(now.fear, d.fear_of.foe_at_hand)
	elif nearest < 14.0:
		frighten(id, d.fear_of.foe_near * 0.35)
	elif nearest < INF:
		frighten(id, d.fear_of.foe_far * 0.12)
	if now.get("rests", false):
		return
	# Fear is catching, but nobody runs only because somebody else hurries.
	for other in w.people_near(at, 9.0):
		if other == id or not m.has(other) or now.saw.has(other):
			continue
		if m[other].does == "dead" and m[other].bitten:
			now.saw[other] = true
			frighten(id, d.fear_of.sees_bitten, w.at(other))
		elif m[other].does != "dead" and mood(other) == "panic" and now.fear < d.panic - 12.0:
			frighten(id, d.fear_of.sees_panic * 0.5, m[other].threat)


func _think(id: String, now: Dictionary) -> void:
	if w.time < now.froze:
		w.stop(id)
		return
	var at: Vector2 = w.at(id)
	if w.time < now.held:
		if w.roll() > d.breaks_free:
			w.stop(id)
			return
		now.held = 0.0
	match mood(id):
		"calm", "uneasy":
			now.does = "day"
			_day(id, now, at)
		"afraid":
			_away(id, now, at, false)
		"panic":
			_away(id, now, at, true)


## The day: one place after the other, some time at each.
func _day(id: String, now: Dictionary, at: Vector2) -> void:
	if now.get("rides", "") != "":
		if not _to_car(id, now, at, d.walks * 1.2):
			w.stop(id)
		return
	if now.has("sent"):
		if at.distance_to(w.place(now.sent)) < 3.0:
			w.stop(id)
			if now.sent in exits:
				now.does = "gone"
				w.tell("safe", {"who": id, "at": now.sent})
				w.leaves(id)
		else:
			w.walk(id, w.place(now.sent), d.hurries)
		return
	if now.asks != "":
		if not w.is_foe(now.asks) or now.knows or at.distance_to(w.at(now.asks)) > 30.0:
			now.asks = ""
		elif at.distance_to(w.at(now.asks)) > 2.0:
			w.walk(id, w.at(now.asks), d.walks)
			return
		else:
			w.stop(id)
			if not now.has("asked"):
				now.asked = true
				_say(id, "asks", "say")
			return
	if now.day.is_empty():
		w.stop(id)
		if now.get("faces", "") != "":
			w.turn(id, (w.place(now.faces) - at).angle(), now.thinks)
		return
	var stop: Array = now.day[int(now.i) % now.day.size()]
	var to: Vector2 = w.place(stop[0]) + Vector2.from_angle(float(hash(id) % 628) / 100.0) * 1.5
	if at.distance_to(to) < 1.5:
		w.stop(id)
		now.wait += now.thinks * (4.0 if now.get("rests", false) else 1.0)
		if now.wait >= float(stop[1]) * (0.6 if mood(id) == "uneasy" else 1.0):
			now.wait = 0.0
			now.i = int(now.i) + 1
	elif _road_is_clear(at, to):
		w.walk(id, to, d.walks if mood(id) == "calm" else d.walks * 1.25)
	else:
		w.stop(id)


func _road_is_clear(at: Vector2, to: Vector2) -> bool:
	return traffic == null or not traffic.is_coming(at, at + (to - at).limit_length(3.5))


## Somebody goes to a car on an ordinary day and gets in, as driver if it is theirs.
func ride(id: String, car: String) -> void:
	if m.has(id) and m[id].does not in ["dead", "gone"]:
		m[id].rides = car
		traffic.wait_for(car, id)


## From now on somebody spends the day there, without a hurry.
func stay(id: String, place: String) -> void:
	if m.has(id) and m[id].does not in ["dead", "gone"]:
		m[id].day = [[place, 9999]]
		m[id].i = 0
		m[id].wait = 0.0


## Sends somebody away from where they are or hide: they go there now, and it is their aim from now on.
func send(id: String, to: String) -> void:
	if m.has(id) and m[id].does not in ["dead", "gone"]:
		m[id].erase("hides")
		m[id].sent = to
		m[id].day = [[to, 9999]]
		m[id].i = 0
		m[id].wait = 0.0
		m[id].froze = 0.0
		m[id].fear = maxf(m[id].fear, d.afraid + 15.0)


func _away(id: String, now: Dictionary, at: Vector2, panic: bool) -> void:
	var runs: float = d.bitten_runs if now.bitten else (d.runs if panic else d.hurries)
	# Somebody who can't leave, because of the shooting around them, stays down behind something until the infected are there.
	if now.has("hides") and w.foes_near(at, 9.0).is_empty():
		now.does = "hides"
		if at.distance_to(w.place(now.hides)) > 2.5:
			w.walk(id, w.place(now.hides), runs)
		else:
			w.stop(id)
		return
	var close: bool = now.threat.is_finite() and at.distance_to(now.threat) < (13.0 if panic else 9.0)
	# First away from it, if it is near.
	if close:
		now.does = "flees"
		w.walk(id, _way_out(at, now.threat), runs)
	elif _fetch(id, now, at, runs):
		now.does = "family"
	elif _to_car(id, now, at, runs):
		now.does = "car"
	else:
		now.does = "leaves"
		var out: String = now.get("sent", "")
		if out == "":
			out = now.get("out", "")
			if out == "" or (now.threat.is_finite() and w.time > now.get("chosen", 0.0) + 8.0):
				out = _exit(at, now.threat)
				now.out = out
				now.chosen = w.time
		if out == "":
			w.stop(id)
			return
		var to: Vector2 = w.place(out)
		if out not in exits:  # many who wait in one place don't stand in each other
			var own := to + Vector2.from_angle(hash(id) % 628 / 100.0) * (0.5 + hash(id) % 7 * 0.45)
			to = own if w.way_free(to, own) else to
		if at.distance_to(to) < (4.0 if out in exits else 0.6):
			w.stop(id)
			if out in exits:
				now.does = "gone"
				w.tell("safe", {"who": id, "at": out})
				w.leaves(id)
			return
		if not panic and not _road_is_clear(at, w.at(id) + Vector2.from_angle(w.heading(id)) * 3.5):
			w.stop(id)
			now.thinks = 0.25
		else:
			w.walk(id, to, runs)
	if panic:
		now.scream = float(now.get("scream", 0.0)) - (0.35 + 0.15)
		if now.scream <= 0.0:
			now.scream = lerpf(d.scream_every[0], d.scream_every[1], w.roll())
			w.noise(at, d.scream, "scream", id)


## Away from the threat, but along a way that leads somewhere: of eight directions the best one that isn't a dead end.
func _way_out(at: Vector2, threat: Vector2) -> Vector2:
	var best := at
	var best_worth := -INF
	for i in 8:
		var way := Vector2.from_angle(i * TAU / 8.0 + 0.2)
		var to := at
		for step in [10.0, 6.0, 3.0]:
			if w.way_free(at, at + way * step):
				to = at + way * step
				break
		if to == at:
			continue
		var worth := to.distance_to(threat) - at.distance_to(threat) + 0.15 * at.distance_to(to)
		for foe in w.foes_near(to, 7.0):
			worth -= 7.0
		if worth > best_worth:
			best = to
			best_worth = worth
	return best


## The nearest way out that doesn't lead past what they are running from.
func _exit(at: Vector2, threat: Vector2) -> String:
	var best := ""
	var best_worth := INF
	for name in exits:
		var to: Vector2 = w.place(name)
		var worth := at.distance_to(to)
		if threat.is_finite():
			var on := Geometry2D.get_closest_point_to_segment(threat, at, to)
			if on.distance_to(threat) < 12.0:
				worth += 150.0
		if worth < best_worth:
			best = name
			best_worth = worth
	return best


## Whoever belongs to somebody goes to them first and waits for them. Returns whether that is what they do now.
func _fetch(id: String, now: Dictionary, at: Vector2, runs: float) -> bool:
	var other: String = now.family
	if other == "" or not m.has(other) or not w.is_there(other) or m[other].does in ["dead", "gone"] or m[other].in != "":
		return false
	var to: Vector2 = w.at(other)
	if at.distance_to(to) > 45.0:
		return false
	frighten(other, maxf(0.0, d.afraid + 5.0 - m[other].fear))  # tells them
	if at.distance_to(to) > 3.0:
		w.walk(id, to, runs)
		return true
	return false


func _to_car(id: String, now: Dictionary, at: Vector2, runs: float) -> bool:
	if traffic == null:
		return false
	var car: String = now.get("rides", "") if now.get("rides", "") != "" else now.car
	if car == "" and m.has(now.family):
		car = m[now.family].car
	if car == "" or not traffic.can_board(car):
		now.erase("rides")
		return false
	var to: Vector2 = traffic.door(car)
	if at.distance_to(to) > 60.0 or (now.threat.is_finite() and to.distance_to(now.threat) < 7.0):
		return false
	if at.distance_to(to) < 1.8:
		if traffic.board(car, id, now.car == car):
			now.in = car
			now.erase("rides")
			w.gets_in(id, car)
		return true
	w.walk(id, to, runs)
	return true


## Out of a car again, beside it.
func got_out(id: String, at: Vector2) -> void:
	if m.has(id):
		m[id].in = ""
		m[id].car = ""
		w.gets_out(id, at)


func _speak(id: String, now: Dictionary, dt: float) -> void:
	now.speaks -= dt
	if now.speaks > 0.0:
		return
	now.speaks = lerpf(d.speaks_every[0], d.speaks_every[1], w.roll())
	if now.has("hides") and mood(id) != "calm":
		return  # nobody who hides from shots wants to be heard
	if silent.has(now.get("zone", "")) and mood(id) != "panic":
		return
	var near := false
	for hero in w.heroes():
		near = near or w.at(hero).distance_to(w.at(id)) <= d.speaks_to
	if not near:
		now.speaks = 2.0 + 3.0 * w.roll()
		return
	var about := "bitten" if now.get("hides_it", false) and mood(id) != "panic" and lines.has("bitten") else mood(id)
	_say(id, about, "shout" if mood(id) == "panic" else "say")


func _say(id: String, about: String, how: String) -> void:
	var now: Dictionary = m[id]
	var mine: Array = lines.get(id, {}).get(about, [])
	var all: Array = mine if not mine.is_empty() else lines.get(now.get("zone", ""), {}).get(about, lines.get(about, []))
	if all.is_empty():
		return
	var first := mini(int(w.roll() * all.size()), all.size() - 1)
	var i := -1
	for j in all.size():
		var next := (first + j) % all.size()
		var fresh: bool = next != int(now.get("said", -1)) and w.time - _lately.get(all[next][0], -99.0) > SAME_AFTER
		if fresh:
			i = next
			break
	if i < 0:
		if about != "asks":
			return  # everybody has just heard it
		i = first
	_lately[all[i][0]] = w.time
	now.said = i
	w.say(id, str(all[i][0]), str(all[i][1]), how, 0.0)


func let_go() -> void:
	traffic = null
	w = null


## ---- Saving in the middle

## Everything to remember, as plain data.
func save() -> Dictionary:
	return {"m": m, "lately": _lately, "known": known, "floor": floor_, "silent": silent, "order": _order, "turn": _turn}.duplicate(true)


## Goes on from there, after `setup`. False, and nothing changed, if it makes no sense.
func load(data: Dictionary) -> bool:
	var all := data.duplicate(true)
	m = all.m
	_lately = all.lately
	known = all.known
	floor_ = all.floor
	silent = all.silent
	_order = all.order
	_turn = all.turn
	return true
