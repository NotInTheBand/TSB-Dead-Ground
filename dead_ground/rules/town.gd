extends RefCounted
## Joins townspeople and traffic to the world (docs/BODY.md, "Further parts"):
##   var town = lib.of("rules/town").new()
##   town.setup(w, seed)          # after w.setup. Puts itself into w.guests
## people.gd and traffic.gd know nothing of the world. All they get and give goes through here.

const KIND := "town"
const HEAR := ["engine"]         # too many for the players' news. They see and hear the car itself

var Shape
var people
var traffic

var _w
var _parts := {}
var _infected := {}
var _heroes: Array = []
var _prey: Array = []
var _ids: Array = []
var _holds := {}                 # person -> the infected that holds them
var _coming := {}                # player -> {"car", "how"}: on the way to a car
var _stood := {}                 # player -> {car: Vector2}: where they last saw one that they could take
var _stands := {}                # player at the wheel -> seconds that they want to drive and can't
var _copy := {}
var _kept                        # the world's copy at the last safe place, to notice a new one
var _state                       # the world's state itself, to notice when it was put back


func setup(w, seed_: int, kept := {}) -> void:
	_w = w
	Shape = w.lib.of("rules/shape")
	_parts = {
		"body": w.body,
		"noise": func(kind, at, loud, by): w.noise.make(w, kind, at, loud, by, not kind in HEAR),
		"infected": func(): return _infected,
		"heroes": func(): return _heroes,
		"rise": _rise,
		"say": _say,
		"struck": _struck,
		"dragged": _dragged,
		"bar": _bar,
	}
	_look()
	people = w.lib.of("rules/people").new()
	people.setup(w.lib, _parts, w.scene, seed_, kept)
	traffic = w.lib.of("rules/traffic").new()
	traffic.setup(w.lib, _parts, w.scene, seed_)
	w.guests.append(self)
	_kept = w.saved
	_state = w.s
	_copy = {"people": people.save(), "traffic": traffic.save()}
	_gather()


## The scene is over. World, town, people and cars hold on to each other, so nobody would ever be let go of otherwise.
func close() -> void:
	_w.guests.erase(self)
	_parts.clear()
	people._parts = {}
	traffic._parts = {}
	traffic._people = null
	people = null
	traffic = null
	_w = null


func tick(w, dt: float) -> void:
	# The world keeps a copy at every stove and puts it back when nobody is left. So does the town.
	if not is_same(w.s, _state):
		_state = w.s
		_back()
	elif not is_same(w.saved, _kept):
		_kept = w.saved
		_copy = {"people": people.save(), "traffic": traffic.save()}
	if w.turn % 4 == 0:
		_look()
	_hold_on()
	people.tick(dt)
	traffic.tick(dt)
	_break_through()
	_ride()
	_say_what_stops(dt)
	if w.turn % 4 == 0:
		_remember_cars()
		_gather()


## A shut gate doesn't stop a player's car that has some way on it. The car isn't better for it.
func _break_through() -> void:
	for c in traffic.all:
		if not c.hero or absf(c.speed) < 2.0:
			continue
		var front: Vector2 = c.at + c.nose * (c.half if c.speed > 0.0 else -c.half)
		for id in _w.s.doors:
			var d: Dictionary = _w.s.doors[id]
			if not d.open and d.from.distance_to(d.to) > c.wide * 2.0 and front.distance_to(Geometry2D.get_closest_point_to_segment(front, d.from, d.to)) < 1.0:
				_w.doors.fall(_w, id)
				traffic.hit(c.id, 12.0)


## The world as people and drivers see it.
func _look() -> void:
	_infected = {}
	for i in _w.s.infected.values():
		_infected[i.id] = {"at": i.at, "up": not i.state in ["dead", "lying"], "wild": i.state == "grab" or _holds.values().has(i.id)}
	_heroes = []
	for h in _w.s.heroes.values():
		if h.state != "dead":
			_heroes.append({"id": h.id, "at": h.at, "car": h.get("car", "")})


func _gather() -> void:
	_prey = []
	var who: Dictionary = people.prey()
	who.merge(traffic.prey())
	for id in who:
		_prey.append({"id": id, "at": who[id].at, "loud": who[id].loud})
	_ids = []
	for p in people.all:
		if p.state != "car" and p.state != "inside":
			_ids.append(p.id)
	for c in traffic.all:
		_ids.append(c.id)


func _back() -> void:
	_holds = {}
	_coming = {}
	_stood = {}
	_stands = {}
	people.put_back(_copy.people)
	traffic.put_back(_copy.traffic)
	for h in _w.s.heroes.values():
		if h.get("car", "") != "":
			h.car = ""
	_look()
	_gather()
	_kept = _w.saved


# ---------------------------------------------------------------- saving in the middle (rules/keeping.gd)

func save() -> Dictionary:
	return {"people": people.save(true), "traffic": traffic.save(true), "copy": _copy.duplicate(true), "holds": _holds.duplicate(), "coming": _coming.duplicate(true),
		"infected": _infected.duplicate(true), "heroes": _heroes.duplicate(true), "prey": _prey.duplicate(true), "ids": _ids.duplicate()}


func unfit(from: Dictionary, _s: Dictionary) -> String:
	var now := save()
	var no: String = Shape.wrong(from, now, ["people", "traffic", "copy"])
	for one in [from, from.get("copy")]:
		if no == "" and (not one is Dictionary or not one.get("people") is Dictionary or not one.get("traffic") is Dictionary):
			no = "people or cars are missing"
		if no == "":
			no = people.unfit(one.people, one == from)
		if no == "":
			no = traffic.unfit(one.traffic, one == from)
	if no == "" and not from.ids.all(func(id): return id is String):
		no = "somebody without a name"
	return no


## `whole`: the body has put itself back.
func load(from: Dictionary, whole: bool) -> void:
	_state = _w.s
	_kept = _w.saved
	_copy = from.copy
	people.put_back(from.people, whole)
	traffic.put_back(from.traffic, whole)
	_holds = from.holds if whole else {}
	_coming = from.coming
	_stood = {}
	_infected = from.infected
	_heroes = from.heroes
	_prey = from.prey
	_ids = from.ids


# ---------------------------------------------------------------- what the world asks

func ids() -> Array:
	return _ids


func is_car(id: String) -> bool:
	return traffic.cars.has(id)


func shown(w, id: String) -> Dictionary:
	var e: Dictionary = traffic.seen(id) if traffic.cars.has(id) else people.seen(id)
	if e.is_empty():
		return {}
	e = e.duplicate()
	e.at = w.plain(e.at)
	e.facing = snappedf(w.body.facing(id), 0.01)
	if e.has("speed"):
		e.speed = snappedf(e.speed, 0.1)
		e.act = "stand"
	return e


func prey(_w2) -> Array:
	return _prey


func hear(_w2, what: String, at: Vector2, loud: float, by: String) -> void:
	people.heard(what, at, loud, by)


## An infected has reached somebody. Cars count for themselves how many hang on to them.
func caught(w, id: String, by: String) -> void:
	if not people.by_id.has(id) or _holds.has(id) or not people.grab(id, by):
		return
	_holds[id] = by
	var i: Dictionary = w.s.infected[by]
	i.reel = 99.0                       # busy until it is over
	w.body.stop(by)
	w.act(by, "grab")


func _hold_on() -> void:
	for id in _holds.keys():
		var i = _w.s.infected.get(_holds[id])
		var p = people.by_id.get(id)
		if p == null or p.state != "held":
			_holds.erase(id)
			if i != null and i.state != "dead":
				# It stays over the fallen for a while. That is the moment for everybody else to get away
				i.reel = _w.rng.randf_range(3.0, 7.0) if p != null and p.state == "down" else 0.4
				i.target = ""
				i.lost = 9.0
				i.state = "come"
				i.place = i.at
				_w.act(i.id, "search" if i.reel > 1.0 else "stand")
		elif i == null or i.state == "dead" or i.reel < 50.0:
			_holds.erase(id)               # shot, thrown or hit
			people.let_go(id)


func _rise(e: Dictionary) -> void:
	e.look = e.look.duplicate()
	e.look["limps"] = e.limps
	e.look["name"] = e.name
	_w.infected.add(_w, {"id": e.id, "kind": "stander", "at": e.at, "facing": e.facing, "look": e.look, "lying": true, "snow": 0.0})
	_w.infected.rise(_w, e.id)


func _say(e: Dictionary) -> void:
	var far := 45.0 if e.how == "shout" else 22.0
	for h in _w.s.heroes.values():
		if h.state == "dead" or h.at.distance_to(e.at) > far:
			continue
		var one := e.duplicate()
		var g: Dictionary = _w.noise.guess(_w, h, e.at, far)
		one.at = _w.plain(g.at)
		one["off"] = snappedf(g.off, 0.1)
		_w.tell(h.id, one)


func _struck(id: String, speed: float, way: Vector2) -> void:
	var i = _w.s.infected.get(id)
	if i:
		_w.infected.hurt(_w, i, speed * people._d.car_hurts, i.at - way, "car", 2.5, speed * 0.2)
		i.target = ""
		i.state = "dead" if i.health <= 0.0 else "come"
		i.place = i.at


func _dragged(who: String, car: String, by: String) -> void:
	var h = _w.s.heroes.get(who)
	if h == null:
		traffic.get_out(who)
		return
	get_out(h)
	if h.get("car", "") == "" and _w.s.infected.has(by):
		var i: Dictionary = _w.s.infected[by]
		i.state = "grab"
		i.target = who
		_w.body.stop(by)
		_w.act(by, "grab")
		_w.fight.held(_w, h, by)
	else:
		traffic.fright_off(car)


func _bar(door: String, on: bool, by: String) -> void:
	var d = _w.s.doors.get(door)
	if d == null or d.broken:
		return
	if on and d.open:
		_w.doors.swing(_w, door, false, by)
	d.barred = on


# ---------------------------------------------------------------- players and cars

## A wish that is about cars. null: isn't, the world goes on with it.
func wish(w, h: Dictionary, what: Dictionary):
	var do: String = str(what.get("do", ""))
	var inside: String = h.get("car", "")
	if inside == "":
		if do in ["go", "hold", "attack", "use", "help"]:
			_coming.erase(h.id)
		if do != "use" or not traffic.cars.has(str(what.get("target", ""))) or h.state != "up":
			return null
		var c = traffic.cars[what.target]
		if not _knows(h, c):
			var last = _stood.get(h.id, {}).get(c.id)
			if last == null:
				return "You don't see that"
			h.doing = {}
			h.want = {"kind": "go", "at": last, "run": bool(what.get("run", false))}		# it isn't there any more, which they see once they are
			return ""
		# a click that says no more than "this car": put in what it lacks, or else take the wheel if it is free
		var how := str(what.get("how", ""))
		if not how in ["drive", "in", "fit"]:
			how = "fit" if c.needs != "" else ("drive" if c.driver == "" else "in")
		if how == "fit":
			if c.needs == "":
				return "Not here"
			if w.things.has(h, c.needs) == 0:
				return traffic.lacks(h.id, c.id)
		_coming[h.id] = {"car": c.id, "how": how}
		h.doing = {}
		h.want = {"kind": "go", "at": traffic.door(c.id), "run": bool(what.get("run", false))}
		return ""
	if do == "go" and traffic.cars[inside].driver == "" and str(traffic.take_wheel(h.id)) == "":
		w.act(h.id, "sit")		# whoever sits in there alone and points somewhere wants to go there
	var drives: bool = traffic.cars[inside].driver == h.id
	match do:
		"go":
			if not drives:
				return "You aren't at the wheel"
			var at = what.get("at")
			return traffic.drive_to(h.id, at if at is Vector2 else Vector2(at[0], at[1]))
		"hold":
			if drives:
				traffic.brake(h.id)
			return ""
		"use":
			match str(what.get("how", "")):
				"horn":
					if drives:
						traffic.honk(h.id)
					return ""
				"off":
					if drives:
						traffic.turn_off(h.id)
					return ""
				"start":
					return traffic.start(h.id)
				"lights":
					if not drives:
						return "You aren't at the wheel"
					if not traffic.cars[inside].engine:
						return "Start it first"
					traffic.cars[inside].dark = not traffic.cars[inside].dark
					if w.has_meta("lights"):
						w.remove_meta("lights")
					return ""
			return "" if get_out(h) else "It is moving too fast"
		"attack", "ability", "help", "stance":
			return "Not from in here"
	return null


func get_out(h: Dictionary) -> bool:
	var at: Vector2 = traffic.get_out(h.id)
	if at == Vector2.INF:
		return false
	h.car = ""
	h.at = at
	h.from = at
	if _w.body.has_method("seat"):
		_w.body.seat(h.id, "", at)
	return true


## Somebody's player is gone (rules/coming.gd). A car they drove stops.
func left(w, h: Dictionary) -> void:
	if not is_same(w.s, _state):
		_state = w.s
		_back()
	_coming.erase(h.id)
	if h.get("car", "") != "":
		traffic.cars[h.car].speed = 0.0
		get_out(h)
	_look()


## Does the person see the car, or does it still stand where they saw it last? One finds its door without looking at it.
func _knows(h: Dictionary, c) -> bool:
	return h.seen.has(c.id) or _stood.get(h.id, {}).get(c.id, Vector2.INF).distance_to(c.at) < 0.5


func _remember_cars() -> void:
	for h in _w.s.heroes.values():
		for c in traffic.all:
			if c.players and h.seen.has(c.id):
				if not _stood.has(h.id):
					_stood[h.id] = {}
				_stood[h.id][c.id] = c.at


## Whoever wants to drive and stands behind something hears it once.
func _say_what_stops(dt: float) -> void:
	for h in _w.s.heroes.values():
		var c = traffic.cars.get(h.get("car", ""))
		if c != null and c.state == "burnt":
			if _stands.get(h.id, 0.0) >= 0.0:
				_stands[h.id] = -1.0
				_w.tell(h.id, {"kind": "no", "text": "This car is finished. Get out and walk"})
			continue
		if c == null or c.driver != h.id or c.mode != "drive" or absf(c.speed) > 0.3:
			_stands.erase(h.id)
			continue
		var before: float = _stands.get(h.id, 0.0)
		_stands[h.id] = before + dt
		if before < 3.0 and before + dt >= 3.0:
			_w.tell(h.id, {"kind": "no", "text": "Something is in the way. Wait, or click a way around"})


## Those on the way to a car get in once they are there. Those in one are where it is.
func _ride() -> void:
	for id in _coming.keys():
		var h = _w.s.heroes.get(id)
		var c = traffic.cars.get(_coming[id].car)
		if h == null or c == null or h.state != "up":
			_coming.erase(id)
			continue
		if h.at.distance_to(traffic.door(c.id)) < 1.5 or h.at.distance_to(c.at) < c.wide + 1.3:
			var how: String = _coming[id].how
			_coming.erase(id)
			h.want = {}
			_w.body.stop(id)
			if how == "fit":
				_fit(h, c)
				continue
			var no: String = traffic.board(id, c.id, how)
			if no != "":
				_w.tell(id, {"kind": "no", "text": no})
				continue
			h["car"] = c.id
			if _w.body.has_method("seat"):
				_w.body.seat(id, c.id, c.at)
			_w.act(id, "sit")
			if c.driver == id and not c.engine:
				no = traffic.start(id)
				if no != "":
					_w.tell(id, {"kind": "no", "text": no})
		elif h.want.is_empty():
			_coming.erase(id)
			_w.tell(id, {"kind": "no", "text": "You can't get there"})


## What a player may do with the car beside them, in the form of `at_hand`. null: no car here.
func at_hand(_w2, h: Dictionary):
	var inside: String = h.get("car", "")
	if inside != "":
		var c = traffic.cars[inside]
		var verbs := [_verb("out", "Get out", 0.5, 4.0, absf(c.speed) < 2.0, "It is moving too fast")]
		if c.driver == h.id:
			if not c.engine:
				verbs.push_front(_verb("start", "Start it", traffic.start_seconds(inside), traffic._d.loud.start, c.fuel and c.needs == "" and c.state != "burnt", "It is finished" if c.state == "burnt" else "The tank is empty" if not c.fuel else traffic.lacks(h.id, inside)))
			verbs.append(_verb("horn", "Horn", 0.0, traffic._d.loud.horn, true, ""))
			if c.engine:
				verbs.append(_verb("off", "Turn it off", 0.0, 0.0, true, ""))
		return {"target": inside, "label": traffic._d.kinds[c.kind].label, "verbs": verbs}
	var best = null
	var least := 2.2
	for c in traffic.all:
		if not c.players or c.state == "burnt" or not _knows(h, c):
			continue
		var far: float = h.at.distance_to(Geometry2D.get_closest_point_to_segment(h.at, c.at - c.nose * c.half, c.at + c.nose * c.half)) - c.wide
		if far < least:
			least = far
			best = c
	if best == null:
		return null
	var full: bool = best.riders.size() >= best.seats - 1
	if best.needs != "":
		return {"target": best.id, "label": traffic._d.kinds[best.kind].label, "verbs": [
			_fit_verb(h, best),
			_verb("in", "Get in", 0.5, 4.0, not full, "It is full")]}
	return {"target": best.id, "label": traffic._d.kinds[best.kind].label, "verbs": [
		_verb("drive", "Drive", traffic.start_seconds(best.id), 0.0 if best.engine else traffic._d.loud.start, best.driver == "", "Somebody sits at the wheel"),
		_verb("in", "Get in", 0.5, 4.0, not full, "It is full")]}


func _fit(h: Dictionary, c) -> void:
	if c.needs == "" or _w.things.has(h, c.needs) == 0:
		return
	var v: Dictionary = _fit_verb(h, c)
	_w.things._do(_w, h, "fit", v.label, v.seconds, c.id, h.at)


func _fit_verb(h: Dictionary, c) -> Dictionary:
	return _verb("fit", "Put the %s in" % str(_w.things_data.get(c.needs, {}).get("name", c.needs)).to_lower(), 4.0, 6.0, _w.things.has(h, c.needs) > 0, traffic.lacks(h.id, c.id))


## Somebody has put into a car what it lacked.
func done(w, h: Dictionary, what: Dictionary) -> bool:
	var c = traffic.cars.get(what.target)
	if what.how != "fit" or c == null:
		return false
	if c.needs != "" and w.things.has(h, c.needs) > 0:
		w.things.spend(h, c.needs, 1)
		c.needs = ""
	return true


func _verb(how: String, label: String, seconds: float, loud: float, can: bool, why: String) -> Dictionary:
	return {"how": how, "label": label, "seconds": seconds, "loud": loud, "can": can, "why": "" if can else why}


## For `me.car` in the view. {} on foot.
## Headlights of whoever drives or stands with a running engine.
func lights(n: Dictionary) -> Array:
	var out := []
	for c in traffic.all:
		if c.engine and not c.dark and c.state != "burnt":
			out.append({"id": c.id, "kind": "headlights", "at": c.at + c.nose * c.half, "reach": float(n.headlights), "look": c.nose.angle(), "wide": deg_to_rad(n.headlights_wide)})
	return out


## Whether the headlights of the car that somebody drives are on.
func lights_on(h: Dictionary) -> bool:
	var c = traffic.cars.get(h.get("car", ""))
	return c != null and c.driver == h.id and c.engine and not c.dark


func me(_w2, h: Dictionary) -> Dictionary:
	var c = traffic.cars.get(h.get("car", ""))
	if c == null:
		return {}
	var seats: Array = [c.driver] + c.riders
	while seats.size() < mini(4, c.seats):
		seats.append("")		# free
	var out := {}
	if c.mode == "starting" and c.driver == h.id:
		out.doing = {"what": "start", "label": "Starting the engine", "share": snappedf(clampf(1.0 - (c.ready_at - traffic._time) / maxf(traffic.start_seconds(c.id), 0.1), 0.0, 1.0), 0.01), "target": c.id}
	out.car = {"id": c.id, "kind": c.kind, "loud": c.engine, "name": traffic._d.kinds[c.kind].label, "drives": c.driver == h.id, "speed": snappedf(absf(c.speed), 0.1), "health": roundi(c.health),
		"state": c.state, "engine": c.engine, "starting": c.mode == "starting", "fuel": c.fuel, "seats": seats, "sits": traffic._sits(c)}
	return out


# ---------------------------------------------------------------- the scene's course

## `do`: {"tell": id or "all", "what": {...}}, {"bring": n, "at", "day", "fear"}, {"flee": true}, {"car": id, "change": {...}},
## {"silence": zone, "seconds"}, {"hush": true} ends every talk that goes on, such as the radio's
func do(_w2, d: Dictionary, _who: String) -> bool:
	if d.has("tell"):
		people.tell(d.tell, d.what, d.get("near", []))
	elif d.has("bring"):
		people.bring(int(d.bring), d.at, d.get("day", "leave"), float(d.get("fear", 0.0)))
	elif d.has("flee"):
		traffic.flee()
	elif d.has("car"):
		traffic.change(d.car, d.change)
	elif d.has("silence"):
		people.silence(d.silence, float(d.seconds))
	elif d.has("hush"):
		for t in _w.s.talks:
			_w.s.talked[t.id] = true
		_w.s.talks = []
	else:
		return false
	return true


## `when`: "fled": true, "afraid": 0.0 to 1.0 (share of the town), "fate": [id, "infected" | "dead" | "away"], "in_car": id or "any",
## "person_at": [id, [x, z], metres], "fitted": car (it lacks nothing any more), "runs": car (its engine does)
func when(w, k: String, v):
	match k:
		"fled":
			return traffic.broken
		"afraid":
			return people.share_afraid() >= float(v)
		"fate":
			return people.fates.get(v[0], "") == v[1]
		"person_at":
			return people.by_id.has(v[0]) and people.by_id[v[0]].state == "up" and people.by_id[v[0]].at.distance_to(Vector2(v[1][0], v[1][1])) <= v[2]
		"fitted":
			return traffic.cars.has(v) and traffic.cars[v].needs == ""
		"runs":
			return traffic.cars.has(v) and traffic.cars[v].engine
		"in_car":
			return w.s.heroes.values().any(func(h): return h.get("car", "") != "" and (v is String and v == "any" or h.car == v))
	return null


func keep() -> Dictionary:
	return people.keep()
