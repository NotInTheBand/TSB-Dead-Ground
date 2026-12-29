extends RefCounted
## Joins townspeople and traffic to the world (docs/BODY.md, "Further parts"):
##   var town = lib.of("rules/town").new()
##   town.setup(w, seed)          # after w.setup. Puts itself into w.guests
## people.gd and traffic.gd know nothing of the world. All they get and give goes through here.

const KIND := "town"
const HEAR := ["engine"]         # too many for the players' news. They see and hear the car itself

const WEAK := 25.0           # of 100: whoever gets in hears that the car won't last long
var Shape
var people
var traffic
var _doors := []             # those near a player's car, see _doors_near
var _doors_at := Vector2.INF
var _doors_n := 0
var _doors_of = null
var dwellers                     # only on a land with cities

var _w
var _parts := {}
var _infected := {}
var _heroes: Array = []
var _prey: Array = []
var _ids: Array = []
var _holds := {}                 # person -> the infected that holds them
var _coming := {}                # player -> {"car", "how"}: on the way to a car
var _stood := {}                 # player -> {car: Vector2}: where they last saw one that they could take
var _rides := {}                 # townsperson -> {"car", "to", "day"}: on the way into a player's car, or with "to" out of it once it stands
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
		"havens": func() -> Array:
			var out := []
			for g in _w.guests:
				if g.has_method("havens"):
					out.append_array(g.havens())
			return out,
		"say": _say,
		"struck": _struck,
		"dragged": _dragged,
		"bar": _bar,
	}
	_look()
	people = w.lib.of("rules/people").new()
	people.setup(w.lib, _parts, w.scene, seed_, kept)
	if w.scene.get("land", {}).has("cities"):
		dwellers = w.lib.of("rules/dwellers").new()
		dwellers.setup(w, people)
	traffic = w.lib.of("rules/traffic").new()
	traffic.setup(w.lib, _parts, w.scene, seed_)
	w.guests.append(self)
	_kept = w.saved
	_state = w.s
	if dwellers:
		dwellers.all_at_once()
	_copy = _copy_now()
	_gather()


## The scene is over. World, town, people and cars hold on to each other, so nobody would ever be let go of otherwise.
func close() -> void:
	_w.guests.erase(self)
	_parts.clear()
	people._parts = {}
	traffic._parts = {}
	traffic._people = null
	if dwellers:
		dwellers._people = null
		dwellers._w = null
		people.dwellers = null
		dwellers = null
	if traffic._far_ones != null:
		traffic._far_ones.close()
		traffic._far_ones = null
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
		_copy = _copy_now()
	if w.turn % 4 == 0:
		_look()
	_hold_on()
	if dwellers:
		dwellers.tick()
	people.tick(dt)
	traffic.soft = w.lv("car")
	traffic.tick(dt)
	_break_through()
	_ride()
	_say_what_stops(dt)
	if w.turn % 4 == 0:
		_ride_along()
		_remember_cars()
		_gather()


func _copy_now() -> Dictionary:
	var out := {"people": people.save(), "traffic": traffic.save(), "rides": _rides.duplicate(true)}
	if dwellers:
		out.dwellers = dwellers.save()
	return out


## A shut gate doesn't stop a player's car that has some way on it. The car isn't better for it.
func _break_through() -> void:
	for c in traffic.all:
		if not c.hero or absf(c.speed) < 2.0:
			continue
		var front: Vector2 = c.at + c.nose * (c.half if c.speed > 0.0 else -c.half)
		for id in _doors_near(front):
			var d: Dictionary = _w.s.doors[id]
			if not d.open and d.from.distance_to(d.to) > c.wide * 2.0 and front.distance_to(Geometry2D.get_closest_point_to_segment(front, d.from, d.to)) < 1.0:
				_w.doors.fall(_w, id)
				traffic.hit(c.id, 12.0)


## A large land has thousands of doors: only those within some 20 m of a place, looked up anew after a few metres.
func _doors_near(at: Vector2) -> Array:
	var all: Dictionary = _w.s.doors
	if not is_same(_doors_of, all) or _doors_n != all.size() or _doors_at.distance_to(at) > 5.0:
		_doors_of = all
		_doors_n = all.size()
		_doors_at = at
		_doors = all.keys().filter(func(id): return all[id].from.distance_to(at) < 20.0)
	return _doors.filter(func(id): return all.has(id))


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
	_rides = _copy.get("rides", {}).duplicate(true)
	if dwellers:
		dwellers.put_back(_copy.get("dwellers", {}))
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
	var out := {"people": people.save(true), "traffic": traffic.save(true), "copy": _copy.duplicate(true), "holds": _holds.duplicate(), "coming": _coming.duplicate(true), "rides": _rides.duplicate(true),
		"infected": _infected.duplicate(true), "heroes": _heroes.duplicate(true), "prey": _prey.duplicate(true), "ids": _ids.duplicate(), "stood": _stood.duplicate(true)}
	if dwellers:
		out.dwellers = dwellers.save()
	return out


func unfit(from: Dictionary, _s: Dictionary) -> String:
	var now := save()
	now.erase("stood")		# saves from before December 29 don't have it
	now.erase("dwellers")
	var no: String = Shape.wrong(from, now, ["people", "traffic", "copy"])
	if no == "" and now.keys().any(func(k): return from[k] == null):
		no = "something is empty"
	for one in [from, from.get("copy")]:
		if no == "" and (not one is Dictionary or not one.get("people") is Dictionary or not one.get("traffic") is Dictionary):
			no = "people or cars are missing"
		if no == "":
			no = people.unfit(one.people, one == from)
		if no == "":
			no = traffic.unfit(one.traffic, one == from)
		if no == "" and dwellers and one.has("dwellers"):
			no = dwellers.unfit(one.dwellers)
	if no == "":
		no = Shape.full(from, {"holds": {}, "coming": {}, "infected": {}, "heroes": [], "prey": [], "ids": []})
	for one in [] if no != "" else [[from.coming.values(), {"car": "", "how": ""}], [from.infected.values(), {"at": Vector2.ZERO, "up": true, "wild": true}],
			[from.heroes, {"id": "", "at": Vector2.ZERO, "car": ""}], [from.prey, {"id": "", "at": Vector2.ZERO, "loud": 0.0}]]:
		for x in one[0]:
			if no == "":
				no = Shape.full(x, one[1])
	if no == "" and not from.ids.all(func(id): return id is String):
		no = "somebody without a name"
	var stood = from.get("stood", {})
	if no == "" and not (stood is Dictionary and stood.size() <= 100 and stood.values().all(func(seen): return seen is Dictionary and seen.values().all(func(at): return at is Vector2 and Shape.sane(at)))):
		no = "cars that were seen nowhere"
	return no


## `whole`: the body has put itself back.
func load(from: Dictionary, whole: bool) -> void:
	_state = _w.s
	_kept = _w.saved
	_copy = from.copy
	if dwellers:
		dwellers.put_back(from.get("dwellers", {}))
	people.put_back(from.people, whole)
	traffic.put_back(from.traffic, whole)
	_holds = from.holds if whole else {}
	_coming = from.coming
	_rides = from.get("rides", {})
	_stood = from.stood if whole and from.get("stood") is Dictionary else {}
	_infected = from.infected
	_heroes = from.heroes.filter(func(h): return h is Dictionary and h.get("at") is Vector2 and h.get("car") is String and h.get("id") is String)
	_prey = from.prey
	_ids = from.ids
	if not whole:
		_sit_again(from.traffic.cars)


## The cars were put there anew and are empty. Whoever sat in one sits there again, or else stands beside it.
func _sit_again(were: Array) -> void:
	for h in _w.s.heroes.values():
		var id: String = h.get("car", "")
		if id == "":
			continue
		var drove: bool = were.any(func(c): return c.id == id and c.driver == h.id)
		if h.state == "up" and (traffic.board(h.id, id, "drive" if drove else "in") == ""):
			if _w.body.has_method("seat"):
				_w.body.seat(h.id, id, traffic.cars[id].at)
			_w.act(h.id, "sit")
			continue
		h.car = ""
		if traffic.cars.has(id):
			h.at = traffic.door(id)
			_w.body.put(h.id, "hero", h.at, h.facing, {"role": h.role})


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
	if e.get("kind", "") == "car":
		e.boot = w.s.heroes.values().any(func(h): return h.get("boot", "") == id)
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
		if how == "boot" and not w.boots.is_there(w, c.id):
			return "Not here"
		if not how in ["drive", "in", "fit", "boot"]:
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
				"boot":
					if not w.boots.is_near(w, h, inside):
						return "It is moving too fast"
					w.boots.opened(w, h, inside)
					return ""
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
			_w.tell(h.id, {"kind": "no", "text": "Something is in the way. Click a way around, or get out"})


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
			if how == "boot":
				var v: Dictionary = _w.boots.verb(_w, c.id)
				_w.things._do(_w, h, "boot", v.label, v.seconds, c.id, h.at)
				_w.noise.make(_w, "door", h.at, v.loud, h.id)
				continue
			var no: String = traffic.board(id, c.id, how)
			if no != "":
				_w.tell(id, {"kind": "no", "text": no})
				continue
			h["car"] = c.id
			if c.health < WEAK:
				_w.tell(id, {"kind": "no", "text": "This car won't last long. %d of 100 left" % ceili(c.health)})
			_w.boots.rides(_w, c.id)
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
		if _w.boots.is_there(_w, inside) and h.boot == "":
			verbs.append(_verb("boot", "Open the boot", 0.0, 0.0, absf(c.speed) < 2.0, "It is moving too fast"))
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
	var boot: Array = [_w.boots.verb(_w, best.id)] if h.boot == "" else []
	if best.needs != "":
		return {"target": best.id, "label": traffic._d.kinds[best.kind].label, "verbs": [
			_fit_verb(h, best),
			_verb("in", "Get in", 0.5, 4.0, not full, "It is full")] + boot}
	return {"target": best.id, "label": traffic._d.kinds[best.kind].label, "verbs": [
		_verb("drive", "Drive", traffic.start_seconds(best.id), 0.0 if best.engine else traffic._d.loud.start, best.driver == "", "Somebody sits at the wheel"),
		_verb("in", "Get in", 0.5, 4.0, not full, "It is full")] + boot}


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
	out.car = {"id": c.id, "kind": c.kind, "loud": c.engine, "side": c.mode == "drive" and traffic.short_way.has(c.id), "name": traffic._d.kinds[c.kind].label, "drives": c.driver == h.id, "speed": snappedf(absf(c.speed), 0.1), "health": roundi(c.health),
		"state": c.state, "engine": c.engine, "starting": c.mode == "starting", "fuel": c.fuel, "seats": seats, "sits": traffic._sits(c)}
	return out


# ---------------------------------------------------------------- the scene's course

## Townspeople who ride with the players. They get in and out while the car stands.
func _ride_along() -> void:
	for id in _rides.keys():
		var p = people.by_id.get(id)
		var c = traffic.cars.get(_rides[id].car)
		if p == null or c == null or c.state == "burnt" and p.state != "car":
			_rides.erase(id)
		elif _rides[id].has("to"):
			if p.state != "car":
				_rides.erase(id)
			elif absf(c.speed) < 0.4:
				var out: Dictionary = _rides[id]
				_rides.erase(id)
				people.out_of_car(id, traffic.get_out(id))
				if out.to != null:
					people.tell(id, {"day": out.day})
					people.tell(id, {"walk": out.to})
		elif p.state == "up" and absf(c.speed) < 0.4:
			var door: Vector2 = traffic.door(c.id)
			if p.at.distance_to(door) < 2.0 and traffic.board(id, c.id, "in", false) == "":
				people._sit_down(p, c.id)
				_rides.erase(id)
			elif not p.goes or p.goal.distance_to(door) > 1.5:
				people.tell(id, {"walk": _w.plain(door)})


## `do`: {"tell": id or "all", "what": {...}}, {"bring": n, "at", "day", "fear"}, {"flee": true}, {"car": id, "change": {...}},
## {"joins": id, "car"}: gets into that car, {"gets_out": id, "to": place, "day"}: out of the car they are in, as soon as it stands,
## {"drives": kind, "from", "to", "flash": true}: one more car on the roads, {"no_more_cars": true},
## {"silence": zone, "seconds"}, {"hush": true} ends every talk that goes on, such as the radio's
func do(_w2, d: Dictionary, _who: String) -> bool:
	if d.has("tell"):
		people.tell(d.tell, d.what, d.get("near", []))
	elif d.has("bring"):
		people.bring(int(d.bring), d.at, d.get("day", "leave"), float(d.get("fear", 0.0)))
	elif d.has("flee"):
		traffic.flee()
	elif d.has("joins"):
		_rides[d.joins] = {"car": d.car}
	elif d.has("gets_out"):
		var car: String = traffic.sits_in(d.gets_out)
		if car != "":
			_rides[d.gets_out] = {"car": car, "to": d.get("to"), "day": d.get("day", "leave")}
	elif d.has("drives"):
		traffic.bring(d.drives, d.from, d.to, d.get("flash", false))
	elif d.has("no_more_cars"):
		traffic.shut = true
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
## "rides": [id, whether they sit in a car or are on the way into one], "person_at": [id, [x, z], metres], "fitted": car (it lacks nothing any more), "runs": car (its engine does)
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
		"rides":
			return (_rides.has(v[0]) or people.by_id.has(v[0]) and people.by_id[v[0]].state == "car") == v[1]
		"fitted":
			return traffic.cars.has(v) and traffic.cars[v].needs == ""
		"runs":
			return traffic.cars.has(v) and traffic.cars[v].engine
		"in_car":
			return w.s.heroes.values().any(func(h): return h.get("car", "") != "" and (v is String and v == "any" or h.car == v))
	return null


func keep() -> Dictionary:
	return people.keep()
