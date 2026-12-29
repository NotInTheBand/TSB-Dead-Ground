extends RefCounted
## Those who roam: groups of infected on their way over a large land, along its roads, from one place to the next (docs/BODY.md,
## "Those who roam"). They are part of the crowd (rules/crowd.gd), so they cost as little, and become the same ones when somebody is near.
## One loud noise calls the nearest group from far away, never more than one at a time. Where a street has been emptied some of them stay,
## slowly and never while a player is near. A player hears a large group before it is there.
##   "roam": {"groups": [{"id", "count": [8, 14], "lost": 0.9, "in": [x, z, x, z]}], "supply": 120, "keep_from": [[x, z, metres], ...]}
## `in`: the part of the land they stay in, corner to corner. `supply`: how many more may come once groups are gone. After that, nobody.

const CATCHES_UP := 1.5      # times the pace of their group, for whoever fell behind
const LEFT_BEHIND := 30.0    # metres: whoever is farther from the group waits until nobody is near

var d := {}
var _w
var _crowd
var _spots := {}             # name of a point of the roads -> where
var _leads := {}             # -> [[name, metres], ...]
var _map := AStar2D.new()
var _names := []             # number in it -> name of the point
var _numbers := {}           # and back
var _paths := {}             # group -> [points, metres up to each]
var _paths_of = null         # the groups they belong to: another world after a save or a return to the stove


func setup(w, crowd) -> void:
	_w = w
	_crowd = crowd
	d = crowd.d.roam
	var roads: Dictionary = w.scene.get("roads", {})
	for n in roads.get("points", {}):
		var at: Vector2 = w.from_plain(roads.points[n])
		if not w.scene.roam.get("keep_from", []).any(func(k): return at.distance_to(Vector2(k[0], k[1])) < k[2]):
			_spots[n] = at
			_leads[n] = []
	for e in roads.get("ways", []):
		if _spots.has(e.get("from")) and _spots.has(e.get("to")) and not _too_near(e):
			var line: Array = _line(e)
			var far := 0.0
			for k in line.size() - 1:
				far += line[k].distance_to(line[k + 1])
			_leads[e.from].append([e.to, far, line])
			line = line.duplicate()
			line.reverse()
			_leads[e.to].append([e.from, far, line])
	for n in _spots:
		_numbers[n] = _names.size()
		_map.add_point(_names.size(), _spots[n])
		_names.append(n)
	for n in _leads:
		for e in _leads[n]:
			_map.connect_points(_numbers[n], _numbers[e[0]])
	w.s.crowd["roams"] = {}
	w.s.crowd["supply"] = int(w.scene.roam.get("supply", 0))
	w.s.crowd["called"] = -1000.0
	w.s.crowd["new_at"] = float(d.new_every)
	for g in w.scene.roam.get("groups", []):
		_begin(g, d.starts_away)


func _line(e: Dictionary) -> Array:
	return [_spots[e.from]] + e.get("by", []).map(func(p): return _w.from_plain(p)) + [_spots[e.to]]


## A road that leads through a place to stay away from.
func _too_near(e: Dictionary) -> bool:
	var line := _line(e)
	for k in _w.scene.roam.get("keep_from", []):
		var p := Vector2(k[0], k[1])
		for n in line.size() - 1:
			if Geometry2D.get_closest_point_to_segment(p, line[n], line[n + 1]).distance_to(p) < k[2]:
				return true
	return false


func _of(id: String) -> Dictionary:
	for g in _w.scene.roam.get("groups", []):
		if g.id == id:
			return g
	return {}


func _may(g: Dictionary, n: String) -> bool:
	var r: Array = g["in"]
	return not _leads[n].is_empty() and Rect2(r[0], r[1], r[2] - r[0], r[3] - r[1]).has_point(_spots[n])


## A group sets out from a point of the roads at least so far from every player.
func _begin(g: Dictionary, away: float) -> bool:
	var s: Dictionary = _w.s.crowd
	var from: Array = _spots.keys().filter(func(n): return _may(g, n) and _nobody(_spots[n], away))
	if from.is_empty():
		return false
	var rng = _w.rng
	var n: String = from[rng.randi() % from.size()]
	var age: Dictionary = _crowd.d.ages[_crowd._age(float(g.get("lost", 0.5)))]
	var many: int = rng.randi_range(int(g.count[0]), int(g.count[1]))
	s.roams[g.id] = {"points": [_spots[n]], "by": [[n, 0]], "at": n, "s": 0.0, "pace": rng.randf_range(d.pace[0], d.pace[1]), "until": 0.0, "called": false, "groans": 0.0}
	_paths.erase(g.id)
	for j in many:
		var name_ := _w.new_id(g.id) as String
		var i := {"at": _spots[n], "facing": 0.0, "line": -1, "to": 0, "on": 1, "off": rng.randf_range(-0.5, 0.5) * d.wide, "along": rng.randf_range(-0.5, 0.5) * d.long * sqrt(many / 10.0),
			"pace": s.roams[g.id].pace * rng.randf_range(0.95, 1.05), "kind": _crowd._kind(age), "look": {"clothes": age.clothes[rng.randi() % age.clothes.size()]}, "health": -1.0, "herd": g.id, "until": 0.0, "far": false}
		i["at"] = place(i)
		s.on[name_] = i
		_crowd._find_all()
		_crowd._into(Vector2i((i.at / _crowd.SQUARE).floor()), name_)
	return true


func _nobody(at: Vector2, near: float) -> bool:
	return _w.s.heroes.values().all(func(h): return h.at.distance_to(at) >= near)


## Where in the group somebody walks: a little to one side, and a little before or behind the others, on the same road.
func place(i: Dictionary) -> Vector2:
	var g = _w.s.crowd.roams.get(i.herd)
	if g == null:
		return i.get("at", Vector2.ZERO)
	if not _paths.has(i.herd) or not is_same(_paths_of, _w.s.crowd.roams):
		_measure(i.herd)
	var points: Array = _paths[i.herd][0]
	var far: Array = _paths[i.herd][1]
	if points.size() < 2:
		return points[0] + Vector2(i.along, i.off)
	var at: float = clampf(g.s + i.along, 0.0, far[-1])
	var k := 1
	while k < points.size() - 1 and far[k] < at:
		k += 1
	var way: Vector2 = (points[k] - points[k - 1]).normalized()
	return points[k - 1] + way * (at - far[k - 1]) + way.orthogonal() * i.off


func _measure(id: String) -> void:
	if not is_same(_paths_of, _w.s.crowd.roams):
		_paths_of = _w.s.crowd.roams
		_paths = {}
	var points: Array = _w.s.crowd.roams[id].points
	var far := [0.0]
	for k in range(1, points.size()):
		far.append(far[-1] + points[k - 1].distance_to(points[k]))
	_paths[id] = [points, far]


# --- On the way --------------------------------------------------------------------------------------

## Once a second.
func tick(w, dt: float) -> void:
	var s: Dictionary = w.s.crowd
	if w.turn % 200 == 13:
		_who_is_gone(s)
	for id in s.roams.keys():
		var g: Dictionary = s.roams[id]
		if g.until > w.time:
			continue
		if not _paths.has(id) or not is_same(_paths_of, s.roams):
			_measure(id)
		_groan(w, id, g)
		if g.s < _paths[id][1][-1]:
			g.s = minf(g.s + g.pace * dt, _paths[id][1][-1])
			if g.s >= _paths[id][1][-1]:
				g.called = false
				g.until = w.time + w.rng.randf_range(d.rests[0], d.rests[1])
				_fill_up(w, id)
			continue
		_goes_on(id, _anywhere(id))
	if s.supply > 0 and w.time >= s.new_at:
		s.new_at = w.time + d.new_every
		for g in w.scene.roam.get("groups", []):
			if not s.roams.has(g.id):
				var before: int = s.on.size()
				if _begin(g, d.new_away):
					s.supply = maxi(0, s.supply - (s.on.size() - before))
				break


func _count(id: String) -> int:
	var n := 0
	for all in [_w.s.crowd.on, _w.s.crowd.back]:
		for i in all.values():
			n += int(i.line < 0 and i.herd == id)
	return n


## Groups of which nobody is left. Through everybody, so only every ten seconds.
func _who_is_gone(s: Dictionary) -> void:
	var left := {}
	for all in [s.on, s.back]:
		for i in all.values():
			if i.line < 0:
				left[i.herd] = true
	for id in s.roams.keys():
		if not left.has(id):
			s.roams.erase(id)
			_paths.erase(id)


## Many feet and throats: heard from farther than a single one, so that nobody is surprised by them.
func _groan(w, id: String, g: Dictionary) -> void:
	if w.time < g.groans:
		return
	g.groans = w.time + w.rng.randf_range(d.groans[0], d.groans[1])
	var at := place({"herd": id, "along": 0.0, "off": 0.0})
	if not _nobody(at, d.heard) and _count(id) >= d.heard_from:
		w.noise.only_players(w, "groan", at, d.heard, id)


func _anywhere(id: String) -> String:
	var g := _of(id)
	var here: Vector2 = _spots.get(_w.s.crowd.roams[id].at, Vector2.INF)
	var all: Array = _spots.keys().filter(func(n): return _may(g, n) and _spots[n].distance_to(here) > d.goes[0] and _spots[n].distance_to(here) < d.goes[1])
	return all[_w.rng.randi() % all.size()] if not all.is_empty() else ""


## A new way from where the group stands, or from the middle of a road: then by the crossing before them or the one behind,
## whichever is shorter. False if there is none.
func _goes_on(id: String, to: String, called := false) -> bool:
	var g: Dictionary = _w.s.crowd.roams[id]
	if not _paths.has(id) or not is_same(_paths_of, _w.s.crowd.roams):
		_measure(id)
	var points: Array = _paths[id][0]
	var far: Array = _paths[id][1]
	var here := place({"herd": id, "along": 0.0, "off": 0.0}) if points.size() > 1 else points[0] as Vector2
	var best := {}
	for k in g.by.size():
		var n: int = g.by[k][1]
		var is_next: bool = far[n] >= g.s and (k == 0 or far[g.by[k - 1][1]] < g.s)
		var is_last: bool = far[n] <= g.s and (k == g.by.size() - 1 or far[g.by[k + 1][1]] > g.s)
		if to == "" or not is_next and not is_last:
			continue
		var bit := []            # from here to that crossing
		if far[n] >= g.s:
			for q in n + 1:
				if far[q] >= g.s:
					bit.append(points[q])
		else:
			for q in range(points.size() - 1, n - 1, -1):
				if far[q] <= g.s:
					bit.append(points[q])
		var way := _way(g.by[k][0], to)
		if way.is_empty() or not best.is_empty() and best.long <= way.long + absf(far[n] - g.s):
			continue
		var all: Array = [here] + bit.filter(func(p): return p.distance_to(here) > 0.01)
		var by: Array = way.by.map(func(b): return [b[0], b[1] + all.size() - 1])
		best = {"long": way.long + absf(far[n] - g.s), "points": all + way.points.slice(1), "by": by}
	if best.is_empty() or best.points.size() < 2:
		g.until = _w.time + 20.0
		return false
	g.points = best.points
	g.by = best.by
	g.at = to
	g.s = 0.0
	g.until = 0.0
	g.called = called
	_paths.erase(id)
	return true


## The shortest way along the roads, by straight lines from crossing to crossing: {"points", "by": [[crossing, its place in points], ...],
## "long"}, or {}.
func _way(from: String, to: String) -> Dictionary:
	if not _numbers.has(from) or not _numbers.has(to):
		return {}
	var points := [_spots[from]]
	var out := [[from, 0]]
	var far := 0.0
	var at := from
	for n in _map.get_id_path(_numbers[from], _numbers[to]).slice(1):
		var next: String = _names[n]
		var best := []
		for e in _leads[at]:
			if e[0] == next and (best.is_empty() or e[1] < best[1]):
				best = e
		points.append_array(best[2].slice(1))
		far += best[1]
		out.append([next, points.size() - 1])
		at = next
	return {"points": points, "by": out, "long": far} if at == to else {}


# --- What changes their way ----------------------------------------------------------------------------

## A shot carries far over an empty land. The nearest group that isn't after somebody already turns that way: to somewhere near it, not to the spot.
func hear(w, at: Vector2, loud: float) -> void:
	var s: Dictionary = w.s.crowd
	if loud < d.calls_from or w.time < s.called + d.calls_every:
		return
	var best := ""
	var least: float = loud * d.carries
	for id in s.roams:
		if s.roams[id].called:
			continue
		var far := place({"herd": id, "along": 0.0, "off": 0.0}).distance_to(at)
		if far < least:
			least = far
			best = id
	if best == "":
		return
	var about: Vector2 = at + Vector2.from_angle(w.rng.randf() * TAU) * least * d.guess
	var to := ""
	for n in _spots:
		if _may(_of(best), n) and (to == "" or _spots[n].distance_to(about) < _spots[to].distance_to(about)):
			to = n
	if to == "":
		return
	s.called = w.time
	_goes_on(best, to, true)


## Some of them stay where a street has been emptied, if nobody is near who could see it fill.
func _fill_up(w, id: String) -> void:
	var s: Dictionary = w.s.crowd
	var here: Vector2 = _spots[s.roams[id].at]
	if not _nobody(here, d.fills_away):
		return
	for k in _crowd.lines.size():
		var line: Dictionary = _crowd.lines[k]
		var near := -1
		for n in line.points.size() - 1:
			if Geometry2D.get_closest_point_to_segment(here, line.points[n], line.points[n + 1]).distance_to(here) < d.fills_within:
				near = n + 1
		if near < 0:
			continue
		var there := 0
		for all in [s.on, s.back]:
			for i in all.values():
				there += int(i.line == k)
		var lacks: int = int(int(w.scene.crowd[k].get("count", 0)) * d.fills_to) - there
		for name_ in s.on.keys():
			if lacks <= 0:
				break
			var i: Dictionary = s.on[name_]
			if i.line < 0 and i.herd == id:
				lacks -= 1
				_joins(i, k, near)
		return


func _joins(i: Dictionary, k: int, to: int) -> void:
	i.line = k
	i.to = to
	i.on = 1
	i.off = clampf(i.off, -0.5 * _crowd.lines[k].wide, 0.5 * _crowd.lines[k].wide)
	i.herd = ""
	i.erase("along")


## Whose group is gone: the nearest street has one more.
func leave(i: Dictionary) -> void:
	var best := -1
	var least := INF
	var to := 1
	for k in _crowd.lines.size():
		var points: Array = _crowd.lines[k].points
		for n in points.size() - 1:
			var far := Geometry2D.get_closest_point_to_segment(i.at, points[n], points[n + 1]).distance_to(i.at)
			if far < least:
				least = far
				best = k
				to = n + 1
	if best >= 0:
		_joins(i, best, to)


# --- A saved state --------------------------------------------------------------------------------------

func take_up() -> void:
	_paths_of = null


func unfit(s: Dictionary) -> String:
	if not s.get("roams") is Dictionary or not s.get("supply") is int or not s.get("called") is float or not s.get("new_at") is float or s.supply < 0 or s.roams.size() > 200:
		return "nobody knows who roams"
	for id in s.roams:
		var g = s.roams[id]
		if not id is String or _of(id).is_empty() or not g is Dictionary or not g.get("points") is Array or g.points.is_empty() or g.points.size() > 2000 or not g.points.all(func(p): return p is Vector2 and p.is_finite()) \
				or not g.get("by") is Array or g.by.is_empty() or not g.by.all(func(b): return b is Array and b.size() == 2 and b[0] is String and _spots.has(b[0]) and b[1] is int and b[1] >= 0 and b[1] < g.points.size()) \
				or not g.get("at") is String or not _spots.has(g.at) or not g.get("called") is bool:
			return "a group is on no road"
		for n in ["s", "pace", "until", "groans"]:
			if not g.get(n) is float or not is_finite(g[n]):
				return "a group is on no road"
	return ""
