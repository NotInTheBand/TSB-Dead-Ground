extends RefCounted
## Cars that stand, for whoever walks. The game knows nothing of our cars, so its ways lead straight through them. Here a way
## is bent around them, corner by corner. Where the ways are the Yard's own, a car that stands fills its place in them instead. A car that moves everybody has to watch out for, as in body_yard/ground.gd.

const AFTER := 1.0           # seconds a car has to stand
const ROOM := 0.2            # how near one gets to it
const TURN := 0.12           # corners of a way lie this much farther out
const DEEP := 4              # cars, one after the other, in one bit of a way

var changed := false         # a car came or went since the last look: old ways may be wrong

var _boxes := {}             # id -> {at, on, half, reach, stands}
var _filled := {}            # id -> cells of the plan


## Twenty times a second. `men`: of body.gd. `plan`: body_yard/ground.gd, if that finds the ways. Then nobody needs the functions below.
func tick(men: Dictionary, dt: float, plan = null) -> void:
	_look(men, dt)
	if plan == null:
		return
	for id in _boxes:
		var b: Dictionary = _boxes[id]
		if b.stands >= AFTER and not _filled.has(id) and plan.far:
			_filled[id] = null
			plan.far.park_box(id, b.at, b.half - Vector2(ROOM, ROOM), b.on.angle())
		elif b.stands >= AFTER and not _filled.has(id):
			_filled[id] = plan._cells_of_box(b.at, b.half - Vector2(ROOM, ROOM), b.on.angle(), Vector2(ROOM, ROOM))
			plan._fill(_filled[id], 1)
	for id in _filled.keys():
		if not _boxes.has(id) or _boxes[id].stands < AFTER:
			if plan.far:
				plan.far.unpark(id)
			else:
				plan._fill(_filled[id], -1)
			_filled.erase(id)


func _look(men: Dictionary, dt: float) -> void:
	for id in _boxes.keys():
		if not men.has(id):
			changed = changed or _boxes[id].stands >= AFTER
			_boxes.erase(id)
	for id in men:
		var m = men[id]
		if m.kind != "car" or not "wheels" in m:
			continue
		if not _boxes.has(id):
			_boxes[id] = {"at": m.at, "on": Vector2.from_angle(m.facing), "stands": AFTER, "half": Vector2(float(m.look.get("long", 4.0)), float(m.look.get("wide", 1.8))) * 0.5 + Vector2(ROOM, ROOM)}
			_boxes[id].reach = _boxes[id].half.length()
			changed = true
			continue
		var b: Dictionary = _boxes[id]
		if b.at.distance_squared_to(m.at) > 0.0001:
			changed = changed or b.stands >= AFTER
			b.stands = 0.0
			b.at = m.at
			b.on = Vector2.from_angle(m.facing)
		elif b.stands < AFTER:
			b.stands += dt
			changed = changed or b.stands >= AFTER


## The first standing car between two places, or "". Whoever begins inside of one may leave it.
func between(a: Vector2, b: Vector2) -> String:
	var best := ""
	var first := 2.0
	for id in _boxes:
		var c: Dictionary = _boxes[id]
		if c.stands < AFTER:
			continue
		if Geometry2D.get_closest_point_to_segment(c.at, a, b).distance_squared_to(c.at) > c.reach * c.reach:
			continue
		var at := _enters(c, a, b)
		if at < first:
			first = at
			best = id
	return best


func is_in(at: Vector2) -> bool:
	for c in _boxes.values():
		if c.stands >= AFTER and at.distance_squared_to(c.at) < c.reach * c.reach:
			var p := _in(c, at)
			if absf(p.x) < c.half.x and absf(p.y) < c.half.y:
				return true
	return false


## Where the line from a to b comes into the box, 0 to 1, or 2: not at all.
func _enters(c: Dictionary, a: Vector2, b: Vector2) -> float:
	var from := _in(c, a)
	if absf(from.x) < c.half.x and absf(from.y) < c.half.y:
		return 2.0
	var by := _in(c, b) - from
	var low := 0.0
	var high := 1.0
	for i in 2:
		if absf(by[i]) < 0.00001:
			if absf(from[i]) >= c.half[i]:
				return 2.0
			continue
		var p: float = (-c.half[i] - from[i]) / by[i]
		var q: float = (c.half[i] - from[i]) / by[i]
		low = maxf(low, minf(p, q))
		high = minf(high, maxf(p, q))
	return low if low < high else 2.0


func _in(c: Dictionary, p: Vector2) -> Vector2:
	var d: Vector2 = p - c.at
	return Vector2(d.dot(c.on), d.dot(c.on.orthogonal()))


## The places on the way from a to b, without a, b last. [] if there is no way around. `clear`: is there no wall between two places?
## Somebody who wants into a car ends beside it.
func around(a: Vector2, b: Vector2, clear: Callable, deep := DEEP) -> Array:
	var id := between(a, b)
	if id == "":
		return [b]
	if deep == 0:
		return []
	var c: Dictionary = _boxes[id]
	var end := _in(c, b)
	if absf(end.x) < c.half.x and absf(end.y) < c.half.y:
		return around(a, a.lerp(b, _enters(c, a, b)).move_toward(a, 0.05), clear, deep - 1)
	var corners := []
	for s in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1), Vector2(-1, 1)]:
		var h: Vector2 = (c.half + Vector2(TURN, TURN)) * s
		corners.append(c.at + c.on * h.x + c.on.orthogonal() * h.y)
	var ways := []
	for i in 4:
		if _enters(c, a, corners[i]) > 1.0:
			for turn in [0, 1, -1]:
				var list: Array = [corners[i]] if turn == 0 else [corners[i], corners[(i + turn + 4) % 4]]
				if _enters(c, list[-1], b) > 1.0:
					ways.append([_long(a, list + [b]), list + [b]])
	ways.sort_custom(func(x, y): return x[0] < y[0])
	for w in ways:
		var out := []
		var last := a
		for p in w[1]:
			var bit := around(last, p, clear, deep - 1)
			if bit.is_empty() or bit[-1] != p:
				out = []
				break
			for q in bit:
				if not clear.call(last, q):
					out = []
					break
				out.append(q)
				last = q
			if out.is_empty():
				break
		if not out.is_empty():
			return out
	return []


func _long(a: Vector2, list: Array) -> float:
	var out := 0.0
	for p in list:
		out += a.distance_to(p)
		a = p
	return out
