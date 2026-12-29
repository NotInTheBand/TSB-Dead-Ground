extends RefCounted
## The roads of a scene as a net of lanes. Works out once which lane leads into which and which turns cross each other.
## Everybody drives on the right.

class Piece:
	var id := 0
	var from := ""                 # points of the net. A turn has the same one twice
	var to := ""
	var turn := false
	var points := PackedVector2Array()
	var far := PackedFloat32Array()
	var length := 0.0
	var speed := 9.0
	var next: Array[int] = []
	var against := {}              # turns that may not be used at the same time
	var back := -1                 # the lane in the other direction
	var wide := 3.2
	var main := false

const STEP := 2.0

var pieces: Array[Piece] = []
var spots := {}                    # name -> Vector2
var ways_at := {}                  # name -> how many roads meet there
var starts := {}                   # name -> [lanes that begin there]
var ends := {}                     # name -> [lanes that end there]

var _led_to := {}                  # lanes that another one leads into
var _fastest := 1.0


func setup(roads: Dictionary) -> void:
	for n in roads.get("points", {}):
		var p: Array = roads.points[n]
		spots[n] = Vector2(p[0], p[1])
		ways_at[n] = 0
		starts[n] = []
		ends[n] = []
	for w in roads.get("ways", []):
		if spots.has(w.get("from")) and spots.has(w.get("to")):
			ways_at[w.from] += 1
			ways_at[w.to] += 1
	for w in roads.get("ways", []):
		if not (spots.has(w.get("from")) and spots.has(w.get("to"))):
			push_error("Dead Ground: a road leads to %s, which isn't a point of the net" % [w.get("to")])
			continue
		var line := PackedVector2Array([spots[w.from]])
		for b in w.get("by", []):
			line.append(Vector2(b[0], b[1]))
		line.append(spots[w.to])
		var there := _lane(w, w.from, w.to, line)
		if not w.get("one_way", false):
			line.reverse()
			var back := _lane(w, w.to, w.from, line)
			there.back = back.id
			back.back = there.id
	for n in spots:
		_turns(n)
	for a in pieces:
		if a.turn and ways_at[a.from] > 2:
			for b in pieces:
				if b.turn and b.id > a.id and b.from == a.from and not _same_start(a, b) and _near(a, b) < 2.7:
					a.against[b.id] = true
					b.against[a.id] = true


func _lane(w: Dictionary, from: String, to: String, line: PackedVector2Array) -> Piece:
	var wide := float(w.get("wide", 3.2))
	var side := PackedVector2Array()
	for i in line.size():
		var a := (line[i] - line[maxi(i - 1, 0)]).normalized()
		var b := (line[mini(i + 1, line.size() - 1)] - line[i]).normalized()
		var d := (a + b).normalized()
		var off: float = 0.0 if w.get("one_way", false) else wide * 0.5
		side.append(line[i] + Vector2(-d.y, d.x) * off / maxf(0.5, absf(d.dot(b if b != Vector2.ZERO else a))))
	var cut_a := _cut(w, from)
	var cut_b := _cut(w, to)
	var p := _piece(_part(side, cut_a, cut_b), float(w.get("speed", 9.0)))
	p.from = from
	p.to = to
	p.wide = wide
	p.main = w.get("main", false)
	starts[from].append(p.id)
	ends[to].append(p.id)
	return p


func _cut(w: Dictionary, n: String) -> float:
	return 0.0 if ways_at[n] < 2 else float(w.get("cut", 7.0))


func _piece(points: PackedVector2Array, speed: float) -> Piece:
	var p := Piece.new()
	p.id = pieces.size()
	p.points = points
	p.far = lengths(points)
	p.length = p.far[-1]
	p.speed = speed
	_fastest = maxf(_fastest, speed)
	pieces.append(p)
	return p


func _turns(n: String) -> void:
	for a: int in ends[n]:
		for b: int in starts[n]:
			if pieces[a].back == b:
				continue
			var from: Vector2 = pieces[a].points[-1]
			var to: Vector2 = pieces[b].points[0]
			var d1 := (from - pieces[a].points[-2]).normalized()
			var d2 := (pieces[b].points[1] - to).normalized()
			var line := PackedVector2Array()
			var bend := absf(d1.angle_to(d2))
			if bend < 0.15:
				line = even([from, to])
			else:
				var hit = Geometry2D.line_intersects_line(from, d1, to, d2)
				line = curve(from, hit if hit != null else (from + to) * 0.5, to)
			var p := _piece(line, minf(pieces[a].speed, lerpf(9.0, 4.2, clampf(bend / 1.5, 0.0, 1.0))))
			p.from = n
			p.to = n
			p.turn = true
			p.next = [b]
			_led_to[b] = true
			pieces[a].next.append(p.id)


func _same_start(a: Piece, b: Piece) -> bool:
	return a.points[0].distance_squared_to(b.points[0]) < 0.01


func _near(a: Piece, b: Piece) -> float:
	var best := INF
	for p in a.points:
		for q in b.points:
			best = minf(best, p.distance_to(q))
	return best


## From one lane to the end at `goal` (a point of the net), or onto the lane `lane`. [] if there is no way.
func route(from: int, goal: String, lane := -1, roll: Callable = Callable()) -> Array:
	var cost := {from: 0.0}
	var came := {}
	var open := [from]
	while not open.is_empty():
		var best := 0
		for i in open.size():
			if cost[open[i]] < cost[open[best]]:
				best = i
		var at: int = open.pop_at(best)
		var p := pieces[at]
		if (lane >= 0 and at == lane and (at != from)) or (lane < 0 and not p.turn and p.to == goal):
			var out := [at]
			while came.has(at):
				at = came[at]
				out.push_front(at)
			return out
		for n in p.next:
			var c: float = cost[at] + pieces[n].length / pieces[n].speed
			if roll.is_valid():
				c += roll.call() * 3.0
			if not cost.has(n) or c < cost[n] - 0.0001 and not came.get(at, -1) == n:
				if not cost.has(n):
					open.append(n)
				cost[n] = c
				came[n] = at
	return []


## The same for a player's car, which may want to go through a whole land of some thousand lanes: from one lane onto another, looking
## first where the goal lies. `side`: how many times as long the lanes beside the main roads count.
func way(from: int, lane: int, side := 1.0) -> Array:
	if not _led_to.has(lane):
		return []
	var goal := pieces[lane].points[0]
	var cost := {from: 0.0}
	var came := {}
	var done := {}
	var open := [[0.0, from]]          # a heap: what is nearest lies in front
	while not open.is_empty():
		var at: int = open[0][1]
		var last: Array = open.pop_back()
		if not open.is_empty():
			_sink(open, last)
		if done.has(at):
			continue
		done[at] = true
		if at == lane and came.has(at):
			var out := [at]
			at = came[at]
			while at != from:
				out.push_front(at)
				at = came[at]
			out.push_front(from)
			return out
		if at == from and came.has(at):
			continue
		for n in pieces[at].next:
			var p := pieces[n]
			var c: float = cost[at] + p.length / p.speed * (1.0 if p.main or p.turn else side)
			if n == lane or not cost.has(n) or c < cost[n] - 0.0001:
				if n == lane and came.has(n) and c >= cost[n]:
					continue
				cost[n] = c
				came[n] = at
				done.erase(n)
				_rise(open, [c + (0.0 if n == lane else p.points[-1].distance_to(goal) / _fastest), n])
	return []


static func _rise(heap: Array, one: Array) -> void:
	var i := heap.size()
	heap.append(one)
	while i > 0:
		var up := (i - 1) >> 1
		if heap[up][0] <= one[0]:
			break
		heap[i] = heap[up]
		i = up
	heap[i] = one


static func _sink(heap: Array, one: Array) -> void:
	var i := 0
	var size := heap.size()
	while true:
		var k := 2 * i + 1
		if k >= size:
			break
		if k + 1 < size and heap[k + 1][0] < heap[k][0]:
			k += 1
		if heap[k][0] >= one[0]:
			break
		heap[i] = heap[k]
		i = k
	heap[i] = one


func long(lanes: Array) -> float:
	var out := 0.0
	for n in lanes:
		out += pieces[n].length
	return out


## The lane that passes nearest: {"piece", "s", "off"}. `along` (a direction) leaves out lanes that lead the other way.
func nearest(at: Vector2, along := Vector2.ZERO) -> Dictionary:
	var got := {"piece": -1, "s": 0.0, "off": INF}
	for p in pieces:
		if p.turn:
			continue
		for i in p.points.size() - 1:
			var a := p.points[i]
			var b := p.points[i + 1]
			var q := Geometry2D.get_closest_point_to_segment(at, a, b)
			var d := q.distance_to(at)
			if d < got.off and (along == Vector2.ZERO or (b - a).dot(along) > 0.0):
				got = {"piece": p.id, "s": p.far[i] + q.distance_to(a), "off": d}
	return got


static func lengths(points: PackedVector2Array) -> PackedFloat32Array:
	var far := PackedFloat32Array([0.0])
	for i in range(1, points.size()):
		far.append(far[-1] + points[i].distance_to(points[i - 1]))
	return far


## Points along a line, never further apart than STEP.
static func even(line: Array) -> PackedVector2Array:
	var out := PackedVector2Array([line[0]])
	for i in range(1, line.size()):
		var a: Vector2 = line[i - 1]
		var b: Vector2 = line[i]
		var n := maxi(1, ceili(a.distance_to(b) / STEP))
		for k in range(1, n + 1):
			out.append(a.lerp(b, float(k) / n))
	return out


static func curve(a: Vector2, by: Vector2, b: Vector2) -> PackedVector2Array:
	var n := maxi(3, ceili((a.distance_to(by) + by.distance_to(b)) / 1.6))
	var out := PackedVector2Array()
	for i in n + 1:
		var t := float(i) / n
		out.append(a.lerp(by, t).lerp(by.lerp(b, t), t))
	return out


## The line without its first `a` and last `b` metres.
static func _part(line: PackedVector2Array, a: float, b: float) -> PackedVector2Array:
	var far := lengths(line)
	var out := [on(line, far, a)]
	for i in range(1, line.size() - 1):
		if far[i] > a + 0.1 and far[i] < far[-1] - b - 0.1:
			out.append(line[i])
	out.append(on(line, far, far[-1] - b))
	return even(out)


static func on(line: PackedVector2Array, far: PackedFloat32Array, s: float) -> Vector2:
	s = clampf(s, 0.0, far[-1])
	var i := clampi(far.bsearch(s) - 1, 0, line.size() - 2)
	var d := far[i + 1] - far[i]
	return line[i].lerp(line[i + 1], (s - far[i]) / d if d > 0.0 else 0.0)
