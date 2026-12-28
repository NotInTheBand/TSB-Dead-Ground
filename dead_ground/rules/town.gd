extends RefCounted
## Joins townspeople and traffic to the world (docs/BODY.md, "Further parts"):
##   var town = lib.of("rules/town").new()
##   town.setup(w, seed)          # after w.setup. Puts itself into w.guests
## people.gd and traffic.gd know nothing of the world. All they get and give goes through here.

const HEAR := ["engine"]         # too many for the players' news. They see and hear the car itself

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
var _copy := {}
var _kept                        # the world's copy at the last safe place, to notice a new one
var _state                       # the world's state itself, to notice when it was put back


func setup(w, seed_: int, kept := {}) -> void:
	_w = w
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


## Under this name the town's part lies in a save (rules/keeping.gd).
func part() -> String:
	return "town"


func save() -> Dictionary:
	return {"people": people.save(), "traffic": traffic.save(), "holds": _holds.duplicate(), "coming": _coming.duplicate(true), "copy": _copy.duplicate(true),
		"infected": _infected.duplicate(true), "heroes": _heroes.duplicate(true), "prey": _prey.duplicate(true), "ids": _ids.duplicate()}


## Once the world has its state back. "" or why not.
func load_state(from: Dictionary) -> String:
	for x in ["people", "traffic", "holds", "coming", "copy", "infected"]:
		if not from.get(x) is Dictionary:
			return "the town isn't in the save"
	for x in ["heroes", "prey", "ids"]:
		if not from.get(x) is Array:
			return "the town isn't in the save"
	if not ["people", "traffic"].all(func(x): return from.copy.get(x) is Dictionary):
		return "the town of the last stove isn't in the save"
	if not from.ids.all(func(id): return id is String) or not (from.heroes + from.prey + from.infected.values()).all(func(e): return e is Dictionary and e.get("at") is Vector2) \
			or not from.prey.all(func(e): return e.get("id") is String and (e.get("loud") is float or e.get("loud") is int)) or not from.holds.values().all(func(id): return id is String) \
			or not from.coming.values().all(func(e): return e is Dictionary and e.get("car") is String and e.get("how") is String):
		return "the town can't be as the save says"
	# the copy of the last stove first: whatever is wrong in it shows now, not when everybody has fallen
	for x in [from.copy, from]:
		var why: String = people.load_state(x.people)
		if why == "":
			why = traffic.load_state(x.traffic)
		if why != "":
			return why
	_holds = from.holds.duplicate()
	_coming = from.coming.duplicate(true)
	_copy = from.copy.duplicate(true)
	_infected = from.infected.duplicate(true)
	_heroes = from.heroes.duplicate(true)
	_prey = from.prey.duplicate(true)
	_ids = from.ids.duplicate()
	_kept = _w.saved
	_state = _w.s
	return ""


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
	_ride()
	if w.turn % 4 == 0:
		_gather()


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
	people.put_back(_copy.people)
	traffic.put_back(_copy.traffic)
	for h in _w.s.heroes.values():
		if h.get("car", "") != "":
			h.car = ""
	_look()
	_gather()
	_kept = _w.saved


# ---------------------------------------------------------------- what the world asks

func ids() -> Array:
	return _ids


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
	_w.infected.add(_w, {"id": e.id, "kind": "stander", "at": e.at, "facing": e.facing, "look": e.look, "lying": true})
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
		var how: String = "drive" if what.get("how", "") == "drive" else "in"
		if not h.seen.has(c.id):
			return "You don't see that"
		_coming[h.id] = {"car": c.id, "how": how}
		h.doing = {}
		h.want = {"kind": "go", "at": traffic.door(c.id), "run": bool(what.get("run", false))}
		return ""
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


## Those on the way to a car get in once they are there. Those in one are where it is.
func _ride() -> void:
	for id in _coming.keys():
		var h = _w.s.heroes.get(id)
		var c = traffic.cars.get(_coming[id].car)
		if h == null or c == null or h.state != "up":
			_coming.erase(id)
			continue
		if h.at.distance_to(traffic.door(c.id)) < 1.5 or h.at.distance_to(c.at) < c.wide + 1.3:
			var no: String = traffic.board(id, c.id, _coming[id].how)
			_coming.erase(id)
			h.want = {}
			_w.body.stop(id)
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
				verbs.push_front(_verb("start", "Start it", traffic.start_seconds(inside), traffic._d.loud.start, c.fuel and c.needs == "", "The tank is empty" if not c.fuel else "It lacks something"))
			verbs.append(_verb("horn", "Horn", 0.0, traffic._d.loud.horn, true, ""))
			if c.engine:
				verbs.append(_verb("off", "Turn it off", 0.0, 0.0, true, ""))
		return {"target": inside, "label": traffic._d.kinds[c.kind].label, "verbs": verbs}
	var best = null
	var least := 2.2
	for c in traffic.all:
		if not c.players or c.state == "burnt" or not h.seen.has(c.id):
			continue
		var far: float = h.at.distance_to(Geometry2D.get_closest_point_to_segment(h.at, c.at - c.nose * c.half, c.at + c.nose * c.half)) - c.wide
		if far < least:
			least = far
			best = c
	if best == null:
		return null
	var full: bool = best.riders.size() >= best.seats - 1
	return {"target": best.id, "label": traffic._d.kinds[best.kind].label, "verbs": [
		_verb("drive", "Drive", traffic.start_seconds(best.id), 0.0 if best.engine else traffic._d.loud.start, best.driver == "", "Somebody sits at the wheel"),
		_verb("in", "Get in", 0.5, 4.0, not full, "It is full")]}


func _verb(how: String, label: String, seconds: float, loud: float, can: bool, why: String) -> Dictionary:
	return {"how": how, "label": label, "seconds": seconds, "loud": loud, "can": can, "why": "" if can else why}


## For `me.car` in the view. {} on foot.
func me(_w2, h: Dictionary) -> Dictionary:
	var c = traffic.cars.get(h.get("car", ""))
	if c == null:
		return {}
	return {"car": {"id": c.id, "name": traffic._d.kinds[c.kind].label, "drives": c.driver == h.id, "speed": snappedf(absf(c.speed), 0.1), "health": roundi(c.health),
		"state": c.state, "engine": c.engine, "starting": c.mode == "starting", "fuel": c.fuel, "seats": c.seats, "sits": traffic._sits(c)}}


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


## `when`: "fled": true, "afraid": 0.0 to 1.0 (share of the town), "fate": [id, "infected" | "dead" | "away"], "in_car": id or "any"
func when(w, k: String, v):
	match k:
		"fled":
			return traffic.broken
		"afraid":
			return people.share_afraid() >= float(v)
		"fate":
			return people.fates.get(v[0], "") == v[1]
		"in_car":
			return w.s.heroes.values().any(func(h): return h.get("car", "") != "" and (v is String and v == "any" or h.car == v))
	return null


func keep() -> Dictionary:
	return people.keep()
