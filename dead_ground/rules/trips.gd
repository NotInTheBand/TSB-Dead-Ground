extends RefCounted
## Cars on their way over a large land (docs/BODY.md, "Long drives"). Far from every player such a car is only a line in a list: which
## lanes, how far along. Once somebody comes near it is a car like any other (rules/traffic.gd), with somebody at the wheel, and with all
## that can happen to it. Once they are gone it goes on as a line again. One that drives into lost land may never arrive: it stands there
## then, doors open, until somebody finds it.
##   in "roads" of the scene: "trips": {"count": 7, "every": [15, 40], "ways": [[from, to], ...], "lost": [[x, z, x, z, chance a minute], ...]}
## A road has to go on from each of those points, or a car that arrives beside a player can only vanish.
## Everything it has to remember lies in `traffic.trips`, a list of plain values: {"kind", "goal", "lanes", "at", "s", "car"}.

const LONG := 420.0          # metres of road that a real car gets at once
const MORE := 160.0          # and the rest once so little is left
const SIDE := 4.0            # times as long the small roads count, so that they keep to the great one

var _on_from := {}           # last lane and number of a way -> the lanes between, once somebody asked
var _t                       # rules/traffic
var _d := {}
var _n := {}
var _ways := {}              # number in `ways` -> its lanes, found at the beginning


func setup(traffic, net: Dictionary) -> void:
	_t = traffic
	_n = net.trips
	_d = traffic._d.trips
	for k in _n.ways.size():
		_ways[k] = _find(_n.ways[k][0], _n.ways[k][1])
	_t.trips = []
	_t.trips_at = 0.0
	for k in int(_n.count):
		var one := _new()
		if not one.is_empty():
			_on(one, _t._dice.randf() * _long(one))
			_t.trips.append(one)


func close() -> void:
	_t = null


func _long(one: Dictionary) -> float:
	return one.lanes.reduce(func(l, n): return l + _t.roads.pieces[n].length, 0.0)


func _new() -> Dictionary:
	var k: int = _t._dice.randi() % _n.ways.size()
	if _ways[k].is_empty():
		return {}
	var kind: String = _t._pick_kind()
	return {"kind": kind, "goal": _n.ways[k][1], "lanes": _ways[k].duplicate(), "at": 0, "s": 1.0 + _t._d.kinds[kind].long * 0.5, "car": ""}


## The best way from one point to another as lanes, whichever lane it begins on.
func _find(from: String, to: String) -> Array:
	var roads = _t.roads
	var best := []
	var least := INF
	for a in roads.starts.get(from, []):
		for b in roads.ends.get(to, []):
			if roads.pieces[a].turn or roads.pieces[b].turn:
				continue
			var lanes: Array = roads.way(a, b, SIDE) if a != b else [a]
			var cost: float = lanes.reduce(func(l, n): return l + roads.pieces[n].length * (1.0 if roads.pieces[n].main or roads.pieces[n].turn else SIDE), 0.0)
			if not lanes.is_empty() and cost < least:
				least = cost
				best = lanes
	return best


## So many metres on. False once it has arrived.
func _on(one: Dictionary, metres: float) -> bool:
	one.s += metres
	while one.s > _t.roads.pieces[one.lanes[one.at]].length:
		if one.at == one.lanes.size() - 1:
			one.s = _t.roads.pieces[one.lanes[one.at]].length
			return false
		one.s -= _t.roads.pieces[one.lanes[one.at]].length
		one.at += 1
	return true


func where(one: Dictionary) -> Vector2:
	if one.car != "" and _t.cars.has(one.car):
		return _t.cars[one.car].at
	var p = _t.roads.pieces[one.lanes[one.at]]
	return _t.roads.on(p.points, p.far, one.s)


## Metres to the nearest player.
func _far(at: Vector2) -> float:
	var far := INF
	for h in _t._parts.heroes.call() if _t._parts.has("heroes") else []:
		far = minf(far, h.at.distance_to(at))
	return far


## Once a second.
func tick() -> void:
	for one in _t.trips.duplicate():
		var far := _far(where(one))
		if one.car != "":
			_look_after(one, far)
			continue
		var p = _t.roads.pieces[one.lanes[one.at]]
		if far < _d.near * 0.6:
			_t.trips.erase(one)      # somebody is suddenly beside it, at the beginning for instance: it was never there
		elif far < _d.near:
			_be_a_car(one, p)
		elif not _on(one, minf(p.speed, _t._d.kinds[one.kind].speed) * _d.share):
			_t.trips.erase(one)
		elif far > _d.away and _is_lost(where(one)):
			_strands(one)
	if _t.trips.size() < int(_n.count) and _t._time >= _t.trips_at and not _t.broken:
		_t.trips_at = _t._time + _t._between(_n.every)
		var one := _new()
		if not one.is_empty() and _far(where(one)) > _d.away:
			_t.trips.append(one)


func _be_a_car(one: Dictionary, p) -> bool:
	var half: float = _t._d.kinds[one.kind].long * 0.5
	var at := where(one)
	if p.turn or one.s < half + 1.0 or one.s > p.length - half - 6.0:
		_on(one, 4.0)                # not in the middle of a crossing
		return false
	if not _t._is_free(at, half * 2.0 + 8.0):
		return false
	var ahead: Vector2 = _t.roads.on(p.points, p.far, one.s + 1.0)
	_t._made += 1
	var c = _t._make("car_%d" % _t._made, one.kind, at, (ahead - at).angle())
	c.driver = _t._people.in_car(c.id, c.at) if _t._people else "nobody"
	c.engine = true
	c.mode = "drive"
	if not _t._to(c, one.goal, one.lanes[one.at], one.s, _next(one)):
		_t._away(c)
		_t.trips.erase(one)
		return false
	c.speed = minf(p.speed, c.top) * 0.6
	one.car = c.id
	return true


## The next bit of the way, as lanes.
func _next(one: Dictionary) -> Array:
	var out := []
	var long := 0.0
	for k in range(one.at, one.lanes.size()):
		out.append(one.lanes[k])
		long += _t.roads.pieces[one.lanes[k]].length
		if long - one.s > LONG and not _t.roads.pieces[one.lanes[k]].turn:
			break
	return out


func _look_after(one: Dictionary, far: float) -> void:
	var c = _t.cars.get(one.car)
	if c == null or c.hero or c.driver == "" or c.mode in ["left", "wild"]:
		_t.trips.erase(one)          # what became of it is a matter for whoever finds it
		if c != null and not c.hero:
			_t.stranded.append(c.id)
			_clear_away()
		return
	if c.mode != "drive":
		return
	var lane: int = c.on[mini(c.seg + 1, c.on.size() - 1)]
	if lane < 0:
		return
	var at: int = one.lanes.find(lane)
	if at < 0:                       # it had to turn round
		var last: int = one.lanes[-1]
		var way: Array = _t.roads.way(lane, last, SIDE) if lane != last else [lane]
		if way.is_empty():
			return
		one.lanes = way
		at = 0
	one.at = at
	one.s = _t._place_on(lane, c.at)
	if far > _d.away and c.health >= 100.0:
		one.car = ""
		_t._away(c)
	elif c.far[-1] - c.s < MORE and c.on[-1] >= 0:
		if c.on[-1] == one.lanes[-1] and not _somewhere_else(one):
			return
		var was: float = c.speed
		if _t._to(c, one.goal, lane, one.s, _next(one)):
			c.speed = was


## Nobody vanishes before somebody's eyes: whoever arrives beside a player drives on to another place.
func _somewhere_else(one: Dictionary) -> bool:
	var k: int = _t._dice.randi() % _n.ways.size()
	if _ways[k].is_empty() or _n.ways[k][1] == one.goal:
		return false                 # another one the next time
	var both := "%d %d" % [one.lanes[-1], k]
	if not _on_from.has(both):
		_on_from[both] = _t.roads.way(one.lanes[-1], _ways[k][-1], SIDE)
	var way: Array = _on_from[both]
	if way.is_empty():
		return false
	one.lanes = one.lanes.slice(one.at) + way.slice(1)
	one.at = 0
	one.goal = _n.ways[k][1]
	return true


# --- Lost land -------------------------------------------------------------------------------------------

func _is_lost(at: Vector2) -> bool:
	for r in _n.get("lost", []):
		if Rect2(r[0], r[1], r[2] - r[0], r[3] - r[1]).has_point(at):
			return _t._dice.randf() < r[4] / 60.0
	return false


## Nobody saw it happen. The car stands across its lane, doors open, and nobody is in it.
func _strands(one: Dictionary) -> void:
	_t.trips.erase(one)
	var p = _t.roads.pieces[one.lanes[one.at]]
	var at := where(one)
	if p.turn or _t.stranded.size() >= int(_d.stranded) and not _clear_away() or not _t._is_free(at, 14.0):
		return
	var way: float = (_t.roads.on(p.points, p.far, one.s + 1.0) - at).angle()
	_t._made += 1
	var c = _t._make("car_%d" % _t._made, one.kind, at + Vector2.from_angle(way + PI / 2) * _d.aside, way + _t._dice.randf_range(0.1, 0.5))
	c.mode = "left"
	c.health = 45.0
	c.state = "damaged"
	c.doors = true
	c.alarm = false
	_t.stranded.append(c.id)


## Never more of them than `stranded`: the oldest one goes that nobody is near and nobody took. False if there is none.
func _clear_away() -> bool:
	_t.stranded = _t.stranded.filter(func(id): return _t.cars.has(id) and not _t.cars[id].hero and not _t.cars[id].players)
	if _t.stranded.size() < int(_d.stranded):
		return true
	for id in _t.stranded:
		if _far(_t.cars[id].at) > _d.away:
			_t.stranded.erase(id)
			_t._away(_t.cars[id])
			return true
	return false


# --- A saved state ---------------------------------------------------------------------------------------

func unfit(from: Dictionary) -> String:
	if from.trips.size() > 200 or from.stranded.size() > 200 or not from.stranded.all(func(id): return id is String):
		return "too many on the road"
	for one in from.trips:
		if not one is Dictionary or not _t._d.kinds.has(one.get("kind")) or not _t.roads.spots.has(one.get("goal")) or not one.get("car") is String \
				or not one.get("lanes") is Array or one.lanes.is_empty() or one.lanes.size() > 4000 or not one.lanes.all(func(n): return n is int and n >= 0 and n < _t.roads.pieces.size()) \
				or not one.get("at") is int or one.at < 0 or one.at >= one.lanes.size() or not one.get("s") is float or not is_finite(one.s):
			return "a car on no road"
	return ""
