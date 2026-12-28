extends RefCounted
## Cars that drive by themselves. They keep to the right, keep their distance, give way at crossings and stop for people, as long as
## whoever drives is calm. Fear (people.gd) makes them quick, then careless: they honk, pass where they shouldn't, run into each
## other, and at last leave the car standing where it is, with the engine running. A standing car blocks the road for all behind it.
## A road is a net of crossings and straight pieces. A car follows lanes ("a>b") and turns ("a>b>c") one after the other.

const STANDS := 0.4  ## m/s, below that a car counts as standing

var w
var people  ## people.gd
var d := {}  ## data/traffic.json
var nodes := {}  ## crossing -> Vector2
var next := {}  ## crossing -> [crossings one can drive to]
var exits := []  ## crossings at which a car is out of the town
var _pieces := {}  ## lane or turn -> {points, at: metres to each point, long}
## cars: id -> all that is to be remembered of one. streams: cars that keep coming from outside.
var m := {"cars": {}, "claims": {}, "streams": [], "made": 0}
var _heroes := []  ## where the players are, once a tick
var _on := {}  ## lane or turn -> ids of the cars on it, foremost first


func setup(world, civilians, data: Dictionary, roads: Dictionary, saved := {}) -> void:
	w = world
	people = civilians
	d = data
	exits = roads.get("exits", [])
	for name in roads.nodes:
		nodes[name] = Vector2(roads.nodes[name][0], roads.nodes[name][1])
		next[name] = []
	for road in roads.roads:
		next[road[0]].append(road[1])
		if not (road.size() > 2 and road[2] == "one way"):
			next[road[1]].append(road[0])
	if not saved.is_empty():
		m = saved


## ---- Where things are

func at(id: String) -> Vector2:
	var car: Dictionary = m.cars[id]
	if car.segs.is_empty():
		return car.at
	var spot := _spot(car.segs[car.i], car.s)
	return spot[0] + Vector2.from_angle(spot[1] + PI / 2) * car.side


func look(id: String) -> float:
	var car: Dictionary = m.cars[id]
	return car.look if car.segs.is_empty() else _spot(car.segs[car.i], car.s)[1] + car.get("askew", 0.0)


func door(id: String) -> Vector2:
	return at(id) + Vector2.from_angle(look(id) - PI / 2) * (kind(id).wide / 2 + 0.8)


func kind(id: String) -> Dictionary:
	return d.kinds[m.cars[id].kind]


## Whether a car would be there in the next moments. People ask before they step into the road.
func is_coming(from: Vector2, to: Vector2) -> bool:
	for id in m.cars:
		var car: Dictionary = m.cars[id]
		if car.v < 1.0:
			continue
		var here := at(id)
		if here.distance_squared_to(from) > 2500.0:
			continue
		var there: Vector2 = here + Vector2.from_angle(look(id)) * (car.v * 2.5 + 2.0)
		var close := Geometry2D.get_closest_points_between_segments(from, to, here, there)
		if close[0].distance_to(close[1]) < 1.8:
			return true
	return false


func _piece(key: String) -> Dictionary:
	if _pieces.has(key):
		return _pieces[key]
	var names := key.split(">")
	var points := PackedVector2Array()
	if names.size() == 2:
		points = _lane(names[0], names[1])
	else:
		var a := _lane(names[0], names[1])[1]
		var b := _lane(names[1], names[2])[0]
		var u: Vector2 = (nodes[names[1]] - nodes[names[0]]).normalized()
		var v: Vector2 = (nodes[names[2]] - nodes[names[1]]).normalized()
		var hit: Variant = Geometry2D.line_intersects_line(a, u, b, v)
		var middle: Vector2 = hit if hit != null and hit.distance_to(nodes[names[1]]) < 15.0 else (a + b) / 2.0
		for i in 9:
			points.append(a.lerp(middle, i / 8.0).lerp(middle.lerp(b, i / 8.0), i / 8.0))
	var far := PackedFloat32Array([0.0])
	for i in range(1, points.size()):
		far.append(far[i - 1] + points[i].distance_to(points[i - 1]))
	_pieces[key] = {"points": points, "at": far, "long": maxf(far[-1], 0.1)}
	return _pieces[key]


func _lane(a: String, b: String) -> PackedVector2Array:
	var from: Vector2 = nodes[a]
	var to: Vector2 = nodes[b]
	var u := (to - from).normalized()
	var right := Vector2(-u.y, u.x) * float(d.lane)
	var corner := minf(d.corner, from.distance_to(to) / 3.0)
	return PackedVector2Array([from + right + u * (corner if next[a].size() > 1 else 0.0), to + right - u * (corner if next[b].size() > 1 else 0.0)])


func _spot(key: String, s: float) -> Array:
	var piece := _piece(key)
	var i := 1
	while i < piece.at.size() - 1 and piece.at[i] < s:
		i += 1
	var a: Vector2 = piece.points[i - 1]
	var b: Vector2 = piece.points[i]
	var part: float = clampf((s - piece.at[i - 1]) / maxf(piece.at[i] - piece.at[i - 1], 0.001), 0.0, 1.0)
	return [a.lerp(b, part), (b - a).angle()]


## ---- Cars come and go

func _car(kind_: String, driver: String) -> Dictionary:
	return {"kind": kind_, "is": "drives", "segs": [], "i": 0, "s": 0.0, "v": 0.0, "side": 0.0, "driver": driver, "owner": driver, "riders": [],
		"blocked": 0.0, "honk": 0.0, "clawed": 0.0, "engine": true, "alarm": -1.0, "noise": 0.0, "at": Vector2.ZERO, "look": 0.0, "pass": "", "looks": 0.0}


## A car that stands somewhere and waits for its owner.
func park(id: String, kind_: String, where: Vector2, look_: float, owner := "") -> void:
	var car := _car(kind_, "")
	car.merge({"is": "parked", "at": where, "look": look_, "owner": owner, "engine": false}, true)
	m.cars[id] = car
	if owner != "" and people.m.has(owner):
		people.m[owner].car = id


## A car that broke down in the road before the scene begins: `part` of the way from one crossing to the next.
func stall(id: String, kind_: String, from: String, to: String, part: float) -> void:
	var car := _car(kind_, "")
	car.merge({"is": "left", "segs": ["%s>%s" % [from, to]], "to": to, "engine": false, "stopped": w.time}, true)
	car.s = _piece(car.segs[0]).long * part
	m.cars[id] = car
	_on.get_or_add(car.segs[0], []).append(id)


## A car on its way from one crossing to another. False if there is no way or no room at its beginning.
func drive(id: String, kind_: String, from: String, to: String, driver: String, riders := []) -> bool:
	var route := _route(from, to)
	if route.size() < 2:
		return false
	var segs := _segs(route)
	for other in _there(segs[0]):
		if m.cars.has(other) and m.cars[other].s < d.kinds[kind_].long + 6.0:
			return false
	var car := _car(kind_, driver)
	car.segs = segs
	car.to = to
	car.v = 6.0
	car.riders = riders
	m.cars[id] = car
	for who in [driver] + riders:
		if not people.m.has(who):
			people.add(who)
		people.m[who].in = id
		people.m[who].car = id
	_on.get_or_add(segs[0], []).append(id)
	return true


## Cars that keep coming: {from, to: [...], every: [s, s], kinds: [...], most, name, begins, ends}.
## `most` counts all cars that drive, or with a name only those of this stream.
func stream(one: Dictionary) -> void:
	m.streams.append({"next": 0.0}.merged(one, true))


func can_board(id: String) -> bool:
	return m.cars.has(id) and m.cars[id].is in ["parked", "drives"] and m.cars[id].v < STANDS and m.cars[id].riders.size() + 1 < int(kind(id).seats)


func board(id: String, who: String, drives := false) -> bool:
	if not can_board(id):
		return false
	var car: Dictionary = m.cars[id]
	if car.driver == "" and (drives or car.owner == who or not w.is_there(car.owner)):
		car.driver = who
		car.engine = true
		car.go = w.time + 6.0
		w.noise(at(id), 30.0, "engine", who)
	else:
		car.riders.append(who)
	return true


## The driver of a parked car doesn't leave before this one is in, or has thought better of it.
func wait_for(id: String, who: String) -> void:
	if m.cars.has(id):
		m.cars[id].get_or_add("waits", []).append(who)


func _someone_to_come(id: String, car: Dictionary) -> bool:
	return _mood(car) in ["calm", "uneasy"] and car.get("waits", []).any(func(who): return people.m.has(who) and people.m[who].get("rides", "") == id)


## Off the kerb and into the nearest lane, if there is a gap in it.
func _pull_out(id: String, car: Dictionary) -> void:
	var from := at(id)
	var best := ""
	var best_far := 30.0
	var best_s := 0.0
	for a in nodes:
		for b in next[a]:
			var lane := _piece("%s>%s" % [a, b])
			var on := Geometry2D.get_closest_point_to_segment(from, lane.points[0], lane.points[1])
			var far := from.distance_to(on) + (3.0 if absf(angle_difference(car.look, (lane.points[1] - lane.points[0]).angle())) > PI / 2 else 0.0)
			if far < best_far:
				best = "%s>%s" % [a, b]
				best_far = far
				best_s = on.distance_to(lane.points[0])
	if best == "":
		return
	for other in _there(best):
		var gap: float = m.cars[other].s - best_s
		if absf(gap) < 7.0 or (gap < 0.0 and -gap < m.cars[other].v * 2.0):
			return
	var names := best.split(">")
	var to: String = car.get("goes_to", _nearest_exit(names[1], names[0]))
	var route := [names[0]] + _route(names[1], to, names[0])
	if route.size() < 2:
		return
	car.segs = _segs(route)
	car.i = 0
	car.s = best_s
	car.to = to
	car.is = "drives"
	var spot := _spot(best, best_s)
	car.side = (from - spot[0]).dot(Vector2.from_angle(spot[1] + PI / 2))
	car.v = 0.0


func _nearest_exit(from: String, not_by := "") -> String:
	var best := from
	var best_far := INF
	for out in exits:
		var route := _route(from, out, not_by)
		var far := 0.0
		for i in range(1, route.size()):
			far += nodes[route[i]].distance_to(nodes[route[i - 1]])
		if not route.is_empty() and far < best_far:
			best = out
			best_far = far
	return best


## The way with the least metres. Cars that stand count as a detour, so that a jam is driven around where that is possible.
func _route(from: String, to: String, not_by := "") -> Array:
	var cost := {from: 0.0}
	var back := {}
	var open := [from]
	while not open.is_empty():
		var here: String = open.reduce(func(a, b): return a if cost[a] <= cost[b] else b)
		open.erase(here)
		if here == to:
			var route := [to]
			while back.has(route[0]):
				route.push_front(back[route[0]])
			return route
		for there in next[here]:
			if here == from and there == not_by:
				continue
			var far: float = cost[here] + nodes[here].distance_to(nodes[there])
			for id in _there("%s>%s" % [here, there]):
				if m.cars.has(id) and m.cars[id].v < STANDS:
					far += 25.0
			if far < cost.get(there, INF):
				cost[there] = far
				back[there] = here
				if there not in open:
					open.append(there)
	return []


func _segs(route: Array) -> Array:
	var segs := []
	for i in range(1, route.size()):
		segs.append("%s>%s" % [route[i - 1], route[i]])
		if i + 1 < route.size():
			segs.append("%s>%s>%s" % [route[i - 1], route[i], route[i + 1]])
	return segs


## ---- Driving

func tick(dt: float) -> void:
	_heroes = w.heroes().map(func(hero): return w.at(hero))
	_sort()
	for one in m.streams:
		_stream(one, dt)
	for id in m.cars.keys():
		var car: Dictionary = m.cars[id]
		match car.is:
			"drives":
				_drive(id, car, dt)
			"parked":
				if car.driver != "" and not _someone_to_come(id, car) and (w.time > car.go or _all_in(car)):
					_pull_out(id, car)
		if m.cars.has(id):
			_sounds(id, car, dt)


func _all_in(car: Dictionary) -> bool:
	var family: String = people.m.get(car.driver, {}).get("family", "")
	return family == "" or family in car.riders or not w.is_there(family)


## The cars on a lane or turn at this moment. Some have gone on or are out of the town since the list was made.
func _there(key: String) -> Array:
	return _on.get(key, []).filter(func(id): return m.cars.has(id) and not m.cars[id].segs.is_empty() and m.cars[id].segs[m.cars[id].i] == key)


func let_go() -> void:
	people = null
	w = null


func _sort() -> void:
	_on.clear()
	for id in m.cars:
		var car: Dictionary = m.cars[id]
		if not car.segs.is_empty():
			_on.get_or_add(car.segs[car.i], []).append(id)
	for key in _on:
		_on[key].sort_custom(func(a, b): return m.cars[a].s > m.cars[b].s)


func _stream(one: Dictionary, dt: float) -> void:
	one.next -= dt
	if one.next > 0.0 or w.time < float(one.get("begins", 0.0)) or w.time > float(one.get("ends", INF)) or m.cars.values().filter(func(c): return c.is == "drives" and (not one.has("name") or c.get("stream") == one.name)).size() >= int(one.most):
		return
	m.made += 1
	var id := "car_%d" % m.made
	if drive(id, one.kinds[int(w.roll() * one.kinds.size()) % one.kinds.size()], one.from, one.to[int(w.roll() * one.to.size()) % one.to.size()], "driver_%d" % m.made):
		one.next = lerpf(one.every[0], one.every[1], w.roll())
		m.cars[id].stream = one.get("name", "")
	else:
		one.next = 1.0


func _mood(car: Dictionary) -> String:
	return people.mood(car.driver) if people.m.has(car.driver) else "calm"


func _drive(id: String, car: Dictionary, dt: float) -> void:
	var mood := _mood(car)
	var own := kind(id)
	var here := at(id)
	# Far from every player a car only minds other cars, and moves in larger steps.
	var far: bool = not _heroes.is_empty() and _heroes.all(func(p): return p.distance_squared_to(here) > d.rests * d.rests)
	car.looks -= dt
	if car.looks <= 0.0 and not far:
		car.looks = 0.4 + 0.2 * w.roll()
		_driver_looks(id, car, here)
	if far:
		car.saves = car.get("saves", 0.0) + dt
		if car.saves < 0.25:
			return
		dt = car.saves
	car.saves = 0.0
	var turning: bool = car.segs[car.i].count(">") == 2
	var wants: float = d.speed[mood] * (0.92 + 0.16 * (float(hash(id) % 100) / 100.0))
	if turning:
		wants = minf(wants, 8.0 if mood == "panic" else 5.0)
	var ahead := _ahead(id, car, mood, here, far)
	var gap: float = ahead.gap
	var speed: float = ahead.v
	# Give way at the next crossing.
	var left: float = _piece(car.segs[car.i]).long - car.s
	if not turning and car.i + 1 < car.segs.size():
		wants = minf(wants, sqrt(25.0 + 2.0 * 3.0 * maxf(left, 0.0))) if mood != "panic" else minf(wants, sqrt(64.0 + 2.0 * 5.0 * maxf(left, 0.0)))
		if left < car.v * car.v / 6.0 + 8.0 and not _claim(id, car, mood) and left < gap:
			gap = left
			speed = 0.0
			ahead = {"gap": gap, "v": 0.0, "id": "", "what": "crossing"}
	# The usual way to follow: as quick as one likes, less the closer one gets.
	var brakes: float = d.brakes
	var keeps: float = d.gap + maxf(0.0, car.v * d.headway * (0.45 if mood == "panic" else 1.0) + car.v * (car.v - speed) / (2.0 * sqrt(own.pulls * brakes * 0.5)))
	if car.get("turned_round", 0.0) > w.time and ahead.what == "car":
		keeps = 0.0  # looks behind them and not at the road
	var pulls: float = own.pulls * (1.0 - pow(car.v / maxf(wants, 0.1), 4.0) - pow(keeps / maxf(gap, 0.1), 2.0))
	car.v = maxf(0.0, car.v + clampf(pulls, -brakes, own.pulls * (1.5 if mood == "panic" else 1.0)) * dt)
	if gap < 0.3:
		if ahead.what in ["person", "foe"]:
			if car.v > 1.0:
				w.run_over(ahead.id, car.v, id)
				people.hurt(ahead.id, car.v * 9.0)
				car.v *= 0.8
		elif car.v - speed > d.crash_speed and ahead.what == "car":
			_crash(id, car.v - speed)
			_crash(ahead.id, car.v - speed)
			return
		else:
			car.v = minf(car.v, speed)
	car.side = move_toward(car.side, -2.0 * d.lane if car["pass"] != "" else 0.0, (1.0 + car.v * 0.25) * dt if car.v > 0.3 else 0.0)
	car.s += car.v * dt
	while car.s > _piece(car.segs[car.i]).long:
		if car.i + 1 >= car.segs.size():
			_arrives(id, car)
			return
		car.s -= _piece(car.segs[car.i]).long
		car.i += 1
		if car.segs[car.i].count(">") == 1:
			for crossing in m.claims.keys():
				if m.claims[crossing] == id and crossing == car.segs[car.i].get_slice(">", 0):
					car.clears = crossing
	if car.has("clears") and car.s > own.long:
		if m.claims.get(car.clears) == id:
			m.claims.erase(car.clears)
		car.erase("clears")
	_waits(id, car, mood, ahead, dt)


## A crossing is for one car at a time, and only if there is room behind it. Whoever is in panic doesn't ask about the room.
func _claim(id: String, car: Dictionary, mood: String) -> bool:
	var crossing: String = car.segs[car.i].get_slice(">", 1)
	var has: String = m.claims.get(crossing, "")
	if has == id:
		return true
	if has != "" and m.cars.has(has) and m.cars[has].is == "drives":
		return false
	if has != "" and m.cars.has(has):
		# It was left standing there. Past it only if it isn't in this very turn.
		if m.cars[has].segs[m.cars[has].i] == car.segs[car.i + 1]:
			return false
	if car.i + 2 < car.segs.size() and mood != "panic":
		for other in _there(car.segs[car.i + 2]):
			if m.cars[other].v < 2.0 and m.cars[other].s - kind(other).long / 2 < kind(id).long + d.gap:
				return false
	m.claims[crossing] = id
	return true


## What is in front on the way: the next car, or somebody in the road.
func _ahead(id: String, car: Dictionary, mood: String, here: Vector2, alone := false) -> Dictionary:
	var best := {"gap": INF, "v": 0.0, "id": "", "what": ""}
	var own := kind(id)
	var far: float = -car.s
	for i in range(car.i, mini(car.i + 4, car.segs.size())):
		for other in _there(car.segs[i]):
			if other == id or other == car["pass"]:
				continue
			var their: Dictionary = m.cars[other]
			if i == car.i and (their.s < car.s or (their.s == car.s and other < id)):
				continue
			if absf(their.side - car.side) > 2.2:
				continue
			var gap: float = far + their.s - (own.long + kind(other).long) / 2.0
			if gap < best.gap:
				best = {"gap": maxf(gap, 0.0), "v": their.v, "id": other, "what": "car"}
		far += _piece(car.segs[i]).long
		if far > d.looks_ahead:
			break
	if alone:
		return best
	# People and infected in the road. A frightened driver no longer brakes for the infected.
	var way := Vector2.from_angle(look(id))
	var reach: float = own.long / 2.0 + 4.0 + car.v * 2.0
	for who in w.all_near(here + way * reach / 2.0, reach / 2.0 + 1.5):
		var foe: bool = w.is_foe(who)
		if foe and mood in ["afraid", "panic"] and car.v > 3.0:
			if w.at(who).distance_to(here) < own.long / 2.0 + 0.8:
				w.run_over(who, car.v, id)
				car.v *= 0.85
			continue
		var to: Vector2 = w.at(who) - here
		var along := to.dot(way)
		if along < own.long / 2.0 - 0.3 or absf(to.cross(way)) > own.wide / 2.0 + 0.55:
			continue
		var gap: float = along - own.long / 2.0
		if mood == "panic" and gap > car.v * 0.8:
			continue  # sees them late
		if gap < best.gap:
			best = {"gap": maxf(gap, 0.0), "v": 0.0, "id": who, "what": "foe" if foe else "person"}
	for thing in w.blocks_near(here + way * reach / 2.0, reach / 2.0 + 1.5):  # cars of players, barriers: {at, r, v}
		var to: Vector2 = thing.at - here
		var along := to.dot(way)
		if along > 0.0 and absf(to.cross(way)) < own.wide / 2.0 + thing.r and along - own.long / 2.0 - thing.r < best.gap:
			best = {"gap": maxf(along - own.long / 2.0 - thing.r, 0.0), "v": thing.get("v", 0.0), "id": "", "what": "block"}
	return best


## Drivers see and hear, too, and whoever sits beside them.
func _driver_looks(id: String, car: Dictionary, here: Vector2) -> void:
	var at_it := 0
	for foe in w.foes_near(here, 30.0):
		var far: float = here.distance_to(w.at(foe))
		if far < 3.2:
			at_it += 1
		if far < 12.0 or (not w.wall_between(here, w.at(foe)) and absf(angle_difference(look(id), (w.at(foe) - here).angle())) < 1.0):
			for who in [car.driver] + car.riders:
				people.frighten(who, 2.5 if far > 12.0 else 9.0, w.at(foe))
	if _mood(car) == "panic" and w.roll() < d.looks_back:
		car.turned_round = w.time + 0.8 + w.roll()
	# They get in sooner or later, if the car can't get away.
	if at_it > 0 and car.v < 1.5:
		car.clawed += 0.5 * at_it
		if car.clawed > d.breaks_in:
			var victim: String = car.driver
			_leave(id, car, true)
			people.bite(victim, 15.0)
	else:
		car.clawed = maxf(0.0, car.clawed - 0.5)


## Standing in a queue: honks, tries to get past, gives up.
func _waits(id: String, car: Dictionary, mood: String, ahead: Dictionary, dt: float) -> void:
	if car["pass"] != "" and (not m.cars.has(car["pass"]) or _is_past(id, car)):
		car["pass"] = ""
	if car.v > STANDS or ahead.gap > 12.0:
		car.blocked = maxf(0.0, car.blocked - 2.0 * dt)
		return
	car.blocked += dt
	car.honk -= dt
	if car.blocked > d.honks_after * (2.0 if mood == "calm" else 1.0) and car.honk <= 0.0:
		car.honk = lerpf(d.honk_every[0], d.honk_every[1], w.roll()) * {"calm": 4.0, "uneasy": 2.0, "afraid": 1.0, "panic": 0.7}[mood]
		w.noise(at(id), d.honk, "horn", id)
		w.tell("honk", {"car": id})
	if ahead.what == "car" and car.blocked > (1.0 if mood in ["afraid", "panic"] else 5.0) and _can_pass(id, car, ahead.id, mood):
		car["pass"] = ahead.id
		car.v = maxf(car.v, 1.0)
		car.blocked = 0.0
		return
	if car.blocked > d.leaves_after.get(mood, INF) * (0.7 + 0.6 * float(hash(id) % 97) / 97.0):
		_leave(id, car, false)


func _is_past(id: String, car: Dictionary) -> bool:
	var other: Dictionary = m.cars[car["pass"]]
	return other.segs.is_empty() or other.segs[other.i] != car.segs[car.i] or car.s > other.s + (kind(id).long + kind(car["pass"]).long) / 2.0 + 1.5


## Past a car that will not move again, on the other lane, if nobody comes there. In panic also past those who only wait.
func _can_pass(id: String, car: Dictionary, other: String, mood: String) -> bool:
	var their: Dictionary = m.cars[other]
	var key: String = car.segs[car.i]
	if key.count(">") != 1 or their.segs.is_empty() or their.segs[their.i] != key:
		return false
	if their.is == "drives" and mood != "panic":
		return false
	var room: float = their.s + kind(other).long + kind(id).long + 2.0
	if room > _piece(key).long:
		return false
	for third in _there(key):
		if third != other and third != id and m.cars[third].s > car.s and m.cars[third].s < room + 4.0:
			return false
	var names := key.split(">")
	var long: float = _piece(key).long
	for coming in _there("%s>%s" % [names[1], names[0]]):
		var there: float = long - m.cars[coming].s
		if there > car.s - 6.0 and there < room + 6.0 + m.cars[coming].v * 4.0:
			return false
	return true


## Everybody gets out. The car stays, engine running, doors open.
func _leave(id: String, car: Dictionary, torn: bool) -> void:
	car.is = "left"
	car.v = 0.0
	car.stopped = w.time
	car["pass"] = ""
	var side := 1.0
	for who in [car.driver] + car.riders:
		if who == "":
			continue
		var place: Vector2 = w.nearest_free(at(id) + Vector2.from_angle(look(id) - PI / 2 * side) * (kind(id).wide / 2 + 0.9) + Vector2.from_angle(w.roll() * TAU) * 0.5)
		people.got_out(who, place)
		if not torn:
			people.frighten(who, 6.0)
		side = -side
	car.driver = ""
	car.riders = []
	for crossing in m.claims.keys():
		if m.claims[crossing] == id and not car.segs[car.i].contains(">%s>" % crossing):
			m.claims.erase(crossing)
	w.tell("car_left", {"car": id})


func _crash(id: String, speed: float) -> void:
	var car: Dictionary = m.cars[id]
	if car.is == "crashed":
		return
	w.noise(at(id), d.crash, "crash", id)
	w.tell("crash", {"car": id, "speed": speed})
	var inside: Array = [car.driver] + car.riders
	if car.is != "parked":
		_leave(id, car, true)
	car.is = "crashed"
	car.engine = false
	car.askew = (w.roll() - 0.5) * 0.9
	if kind(id).alarm and w.roll() < d.alarm_chance:
		car.alarm = w.time + d.alarm_for
	for who in inside:
		if who != "":
			people.hurt(who, maxf(0.0, speed - 6.0) * 5.0 * w.roll())
			people.frighten(who, 45.0)


## Somebody bumps into a parked or left car, or breaks a window of it.
func touch(id: String) -> void:
	if m.cars.has(id) and m.cars[id].is in ["parked", "left"] and kind(id).alarm and m.cars[id].alarm < w.time and w.roll() < d.alarm_chance:
		m.cars[id].alarm = w.time + d.alarm_for
		w.tell("alarm", {"car": id})


func _sounds(id: String, car: Dictionary, dt: float) -> void:
	car.noise -= dt
	if car.noise > 0.0:
		return
	car.noise = 1.5
	if car.alarm > w.time:
		w.noise(at(id), d.alarm, "alarm", id)
	elif car.is == "left" and car.engine:
		w.noise(at(id), d.engine, "engine", id)
		if w.time - car.stopped > d.engine_for:
			car.engine = false


func _arrives(id: String, car: Dictionary) -> void:
	for crossing in m.claims.keys():
		if m.claims[crossing] == id:
			m.claims.erase(crossing)
	for who in [car.driver] + car.riders:
		if people.m.has(who):
			people.m[who].does = "gone"
	w.tell("car_out", {"car": id, "at": car.to, "who": [car.driver] + car.riders})
	m.cars.erase(id)


## ---- Saving in the middle

## Everything to remember, as plain data.
func save() -> Dictionary:
	return {"m": m}.duplicate(true)


## Goes on from there, after `setup`. False, and nothing changed, if it makes no sense.
func load(data: Dictionary) -> bool:
	var all := data.duplicate(true)
	m = all.m
	return true
