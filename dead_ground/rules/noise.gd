extends RefCounted
## Whoever makes a noise tells everybody who can hear it, and nobody exactly where.

const DEAF := {"dead": true, "lying": true, "rising": true, "grab": true}		# `hear` in rules/infected.gd changes nothing for these

# With `saves.ears` (rules/infected.gd) a noise reaches a crowd from the next tick on, the nearest first and never too many at once.
# `w.s.sounding` has those noises, as [{"at", "loud", "by", "new", "ids": who still waits for it}], and isn't there while there are none.
const AT_ONCE := 60			# of them in a tick
const CARRIES := 30.0		# metres. What isn't heard that far is heard at once
const MOST := 12			# noises under way. A thirteenth pushes out the oldest
const SAME := 10.0			# metres. A new noise takes the place of one that is no louder and came from as near as this


## `loud` is how far it can just be heard in the open. `wakes`: whether the infected care.
static func make(w, what: String, at: Vector2, loud: float, by := "", tell_players := true) -> void:
	if loud <= 0.0:
		return
	if w.s.heroes.has(by):
		# their own, for the ring that shows how far it went
		w.tell(by, {"kind": "own", "what": what, "at": w.plain(at), "far": snappedf(loud, 0.1)})
	var inside: String = w.body.is_inside(at)
	_infected_hear(w, at, inside, loud, by)
	if tell_players:
		for h in w.s.heroes.values():
			if h.id == by or h.state == "dead" or at.distance_to(h.at) > loud * 1.3:
				continue
			if not w.s.heroes.has(by):
				w.hero.startle(w, h, at)
			_player_hears(w, h, what, at, inside, loud, by)
	for g in w.guests:
		if g.has_method("hear"):
			g.hear(w, what, at, loud, by)


## Hundreds of them hear one shot. So what costs most comes last: first who it could matter to at all, and only then what lies between.
static func _infected_hear(w, at: Vector2, inside: String, loud: float, by: String) -> void:
	if loud >= CARRIES and w.s.infected.size() > AT_ONCE and w.infected.saves.get("ears", false):
		_goes_out(w, at, loud, by)
	else:
		_told(w, _who_cares(w, w.s.infected.values(), at, inside, loud, by), at, inside, loud, by)


static func _goes_out(w, at: Vector2, loud: float, by: String) -> void:
	var stay := []
	var waits := {}
	for x in w.s.get("sounding", []):
		if x.loud <= loud and x.at.distance_to(at) < SAME:
			# whoever waited for that one hears this one first, or steady fire would never reach those far away
			for id in x.ids:
				waits[id] = true
		else:
			stay.append(x)
	stay.append({"at": at, "loud": loud, "by": by, "new": true, "ids": waits.keys()})
	w.s.sounding = stay.slice(-MOST)


## Once a tick, before they think.
static func tick(w) -> void:
	if not w.s.has("sounding"):
		return
	var all: Array = w.s.sounding
	var room := AT_ONCE
	while room > 0 and not all.is_empty():
		var x: Dictionary = all[0]
		var inside: String = w.body.is_inside(x.at)
		if x.new:
			x.new = false
			x.ids = _in_order(_who_cares(w, w.s.infected.values(), x.at, inside, x.loud, x.by), x.at, x.ids)
		var some := []
		for id in x.ids.slice(0, room):
			if w.s.infected.has(id):
				some.append(w.s.infected[id])
		x.ids = x.ids.slice(room)
		if x.ids.is_empty():
			all.pop_front()
		var who := _who_cares(w, some, x.at, inside, x.loud, x.by)       # much can have happened since
		room -= maxi(1, who.size())
		_told(w, who, x.at, inside, x.loud, x.by)
	if all.is_empty():
		w.s.erase("sounding")


static func _in_order(who: Array, at: Vector2, first: Array) -> Array:
	var waits := {}
	for id in first:
		waits[id] = true
	var order := []
	for i in who:
		order.append([0 if waits.has(i.id) else 1, at.distance_squared_to(i.at), i.id])
	order.sort()
	return order.map(func(o): return o[2])


## What a save says about them, without what can't be.
static func whole(from) -> Array:
	if not from is Array:
		return []
	return from.filter(_is_sane).slice(0, MOST).duplicate(true)


static func _is_sane(x) -> bool:
	return x is Dictionary and x.get("at") is Vector2 and x.at.is_finite() and x.get("loud") is float and x.loud > 0.0 and x.loud < 1000.0 and x.get("by") is String and x.get("new") is bool \
			and x.get("ids") is Array and x.ids.size() < 2000 and x.ids.all(func(id): return id is String)


## Those of them to whom it matters if nothing lies between.
static func _who_cares(w, list: Array, at: Vector2, inside: String, loud: float, by: String) -> Array:
	var ears: float = w.lv("ears")
	var other_house: float = w.numbers.hearing.other_house
	var infected = w.infected
	var loud2 := loud * loud
	var out := []
	for i in list:
		var there: Vector2 = i.at
		if at.distance_squared_to(there) > loud2 or DEAF.has(i.state) or i.id == by:
			continue
		var far: float = (at.distance_to(there) + (other_house if inside != i.inside else 0.0)) / (i.ears * ears)
		if far < loud and not infected.is_past_caring(w, i, far, loud):
			out.append(i)
	return out


static func _told(w, who: Array, at: Vector2, inside: String, loud: float, by: String) -> void:
	var n: Dictionary = w.numbers.hearing
	var ears: float = w.lv("ears")
	var infected = w.infected
	var body = w.body
	for i in who:
		var there: Vector2 = i.at
		var far := at.distance_to(there)
		if not body.sees(at, there):
			far *= n.behind_wall
		if inside != i.inside:
			far += n.other_house
		far /= i.ears * ears
		if far < loud:
			infected.hear(w, i, at, far, loud, by)


## A noise that only people care about, such as the infected's own.
static func only_players(w, what: String, at: Vector2, loud: float, by := "") -> void:
	var inside: String = w.body.is_inside(at)
	for h in w.s.heroes.values():
		if h.state != "dead" and at.distance_to(h.at) < loud:
			w.hero.startle(w, h, at)
			_player_hears(w, h, what, at, inside, loud, by)


static func _player_hears(w, h: Dictionary, what: String, at: Vector2, inside: String, loud: float, by: String) -> void:
	var far: float = _far(w, at, inside, h.at, w.body.is_inside(h.at)) / w.numbers.hearing.player_ears
	if far >= loud:
		return
	var g := guess(w, h, at, loud)
	if w.s.heroes.has(by):
		if g.off > 0.0:
			h.heard[by] = {"at": g.at, "off": g.off, "time": w.time}
		else:
			# in sight: the memory keeps that place, nobody has to hear it
			h.heard.erase(by)
			if what == "step":
				return
	w.tell(h.id, {"kind": "noise", "what": what, "at": w.plain(g.at), "off": snappedf(g.off, 0.1), "loud": snappedf(clampf(1.0 - far / loud, 0.05, 1.0), 0.01)})


## Where somebody believes that it came from. Exact only for whoever sees the place.
static func guess(w, h: Dictionary, at: Vector2, loud: float) -> Dictionary:
	if w.sight.is_in_sight(w, h, at):
		return {"at": at, "off": 0.0}
	var n: Dictionary = w.numbers.hearing
	var off := clampf(n.player_off_min + h.at.distance_to(at) * 0.12, n.player_off_min, n.player_off_max)
	return {"at": at + Vector2.from_angle(w.rng.randf() * TAU) * off * sqrt(w.rng.randf()), "off": off}


static func _far(w, a: Vector2, in_a: String, b: Vector2, in_b: String) -> float:
	var n: Dictionary = w.numbers.hearing
	var far := a.distance_to(b)
	if not w.body.sees(a, b):
		far *= n.behind_wall
	if in_a != in_b:
		far += n.other_house
	return far
