extends RefCounted
## The ground of a land with places in it (docs/FAR.md): body_yard/ground.gd hands everything here once its scene has a "land".
## Each place that is awake has a ground.gd of its own, only as large as the place. All between them is open land, of which only
## the water is known. Ways lead from a gate at the edge of one place over open land to a gate of the next.
##   make_ready(scene)     on any core: the ground of one place, from its scene in coordinates of the land
##   add(id, ground), drop(id)
## Places may touch, as the blocks of a city do. Then there is no open land between them: where both sides of the border are
## free lie the joints of a net, and a way from block to block goes over that net first and is worked out in each block after.

const WET := 4.0            # metres of a square of water
const WIDE := 16.0          # metres of a square of the net over the open land
const JOINT := 10.0         # metres of free border that share one joint
const BORDER := 16.0        # metres between the points of a border whose distances are known
const SQUARE := 32.0        # metres: in which places something lies is looked up by these
const GATES := 4.0          # metres between two places at the edge where one comes in

static var library

var _g:                     # the ground.gd that everybody talks to. It has the bodies, and it has us
	get:
		return _of.get_ref()
var _of: WeakRef
var _all := {}              # place -> its ground
var _rects := {}            # place -> Rect2
var _gates := {}            # place -> points at its edge from which one comes in
var _size := Rect2()
var _wet := PackedByteArray()
var _n := Vector2i.ZERO     # squares of water
var _is_wet := false
var _net: AStarGrid2D
var _outer := {}            # place -> those of its gates that lead into the open
var _joints := {}           # joint -> {"at", "in": {place: point just inside of it}, "to": {place: which of its border points}}
var _of_place := {}         # place -> its joints
var _town: OurNet = null    # the net of the joints
var _group := {}            # place -> number of the places that hang together
var _squares := {}          # Vector2i -> places
var _cars := {}             # car that stands -> [place or "", cells, at, half, facing]


## A net whose pieces have their own lengths: how far one really walks, around houses and fences.
class OurNet extends AStar2D:
	var long := {}

	func _compute_cost(a: int, b: int) -> float:
		return long[a][b]


func setup(ground, scene: Dictionary) -> void:
	_town = OurNet.new()
	_of = weakref(ground)
	var s: Array = scene.size
	_size = Rect2(s[0], s[1], s[2] - s[0], s[3] - s[1])
	_n = Vector2i(ceili(_size.size.x / WET), ceili(_size.size.y / WET))
	_net = AStarGrid2D.new()
	_net.region = Rect2i(0, 0, ceili(_size.size.x / WIDE), ceili(_size.size.y / WIDE))
	_net.cell_size = Vector2(WIDE, WIDE)
	_net.offset = _size.position + Vector2(WIDE, WIDE) / 2.0
	_net.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_net.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_net.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_net.update()
	var water: Array = scene.land.get("water", [])
	_is_wet = not water.is_empty()
	if _is_wet:
		_wet.resize(_n.x * _n.y)
		for r in water:
			for z in range(maxi(0, floori((r[1] - s[1]) / WET)), mini(_n.y, ceili((r[1] + r[3] - s[1]) / WET))):
				for x in range(maxi(0, floori((r[0] - s[0]) / WET)), mini(_n.x, ceili((r[0] + r[2] - s[0]) / WET))):
					_wet[z * _n.x + x] = 1
					_net.set_point_solid(Vector2i(int(x * WET / WIDE), int(z * WET / WIDE)), true)


## Which squares of the net are under water.
func _flood(region: Rect2i) -> void:
	var k := int(WIDE / WET)
	for z in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			for i in k * k:
				var wx := x * k + i % k
				var wz := z * k + i / k
				if wx < _n.x and wz < _n.y and _wet[wz * _n.x + wx]:
					_net.set_point_solid(Vector2i(x, z), true)
					break


func add(id: String, ground) -> void:
	_all[id] = ground
	var s: Array = ground.scene.size
	var r := Rect2(s[0], s[1], s[2] - s[0], s[3] - s[1])
	_rects[id] = r
	for q in _squares_of(r):
		if not _squares.has(q):
			_squares[q] = []
		_squares[q].append(id)
	var gates := PackedVector2Array()
	for side in 4:
		var along := r.size.x if side < 2 else r.size.y
		var n := maxi(2, int(along / GATES))
		for k in n:
			var t := (k + 0.5) / n * along
			var p := Vector2(r.position.x + t, r.position.y + 0.6 if side == 0 else r.end.y - 0.6) if side < 2 else Vector2(r.position.x + 0.6 if side == 2 else r.end.x - 0.6, r.position.y + t)
			var out: Vector2 = p + [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT][side] * 1.5
			if ground.is_free(p) and _dry(out):
				gates.append(p)
	_gates[id] = gates
	_of_place[id] = []
	for other in _beside(id):
		_join(id, other)
	_regroup(id)
	_net.fill_solid_region(_inner(r, ground.scene.get("touches", false)), true)
	for car in _cars.keys():
		if r.has_point(_cars[car][2]):
			_again(car)
	_anew(r)


func drop(id: String) -> void:
	if not _all.has(id):
		return
	var r: Rect2 = _rects[id]
	var squares := _inner(r, _all[id].scene.get("touches", false))
	_net.fill_solid_region(squares, false)
	if _is_wet:
		_flood(squares)
	var beside := _beside(id)
	for j in _of_place[id]:
		for other in _town.get_point_connections(j):
			_town.long[other].erase(j)
		_town.long.erase(j)
		_town.remove_point(j)
		for other in _joints[j].in:
			if other != id:
				_of_place[other].erase(j)
		_joints.erase(j)
	for q in _squares_of(r):
		_squares[q].erase(id)
		if _squares[q].is_empty():
			_squares.erase(q)
	for all in [_all, _rects, _gates, _of_place, _outer, _group]:
		all.erase(id)
	for other in beside:
		_regroup(other)
	for car in _cars.keys():
		if _cars[car][0] == id:
			_again(car)


func drop_all() -> void:
	for id in _all.keys():
		drop(id)


func _squares_of(r: Rect2) -> Array:
	var out := []
	for x in range(floori(r.position.x / SQUARE), ceili(r.end.x / SQUARE)):
		for z in range(floori(r.position.y / SQUARE), ceili(r.end.y / SQUARE)):
			out.append(Vector2i(x, z))
	return out


# ---------------------------------------------------------------- places that touch

## Points along the border of a place and how far it is from each to each. On another core, because it takes a while.
static func border(ground) -> Array:
	var s: Array = ground.scene.size
	var r := Rect2(s[0], s[1], s[2] - s[0], s[3] - s[1]).grow(-0.25)
	var points := PackedVector2Array()
	for side in 4:
		var along := r.size.x if side < 2 else r.size.y
		var n := maxi(1, roundi(along / BORDER))
		for k in n:
			# in the middle of its stretch, or as near to that as it is free
			for o in range(0, int(BORDER)):
				var t := (k + 0.5) / n * along + (o + 1) / 2 * (0.5 if o % 2 == 0 else -0.5)
				var p := Vector2(r.position.x + t, r.position.y if side == 0 else r.end.y) if side < 2 else Vector2(r.position.x if side == 2 else r.end.x, r.position.y + t)
				if ground.is_free(p):
					points.append(p)
					break
	var long := []
	for i in points.size():
		var row := PackedFloat32Array()
		row.resize(points.size())
		long.append(row)
	for i in points.size():
		for k in range(i + 1, points.size()):
			var l: float = INF
			if ground._piece(points[i]) == ground._piece(points[k]):
				l = points[i].distance_to(points[k])
				if not ground.clear(points[i], points[k]):
					l = maxf(l, ground.way(points[i], points[k]))
			long[i][k] = l
			long[k][i] = l
	return [points, long]


func _beside(id: String) -> Array:
	var r: Rect2 = _rects[id]
	return _rects.keys().filter(func(o): return o != id and _shared(r, _rects[o]).size() == 2)


## The border that two rectangles share: from and to, or nothing.
func _shared(a: Rect2, b: Rect2) -> PackedVector2Array:
	for i in 2:
		var k := 1 - i
		var from := maxf(a.position[k], b.position[k])
		var to := minf(a.end[k], b.end[k])
		if to - from < 1.0:
			continue
		var at := INF
		if absf(a.end[i] - b.position[i]) < 0.01:
			at = a.end[i]
		elif absf(b.end[i] - a.position[i]) < 0.01:
			at = a.position[i]
		if at != INF:
			return PackedVector2Array([Vector2(at, from), Vector2(at, to)]) if i == 0 else PackedVector2Array([Vector2(from, at), Vector2(to, at)])
	return PackedVector2Array()


## Joints where one gets from one place into the other.
func _join(id: String, other: String) -> void:
	var line := _shared(_rects[id], _rects[other])
	var along := (line[1] - line[0]).normalized()
	var across := along.orthogonal() * 0.25
	if not _rects[id].has_point(line[0].lerp(line[1], 0.5) + across):
		across = -across
	var from := -1.0
	var x := 0.25
	var l := line[0].distance_to(line[1])
	while x <= l + 0.5:
		var p := line[0] + along * x
		var free: bool = x < l and _all[id].is_free(p + across) and _all[other].is_free(p - across)
		if free and from < 0.0:
			from = x
		if from >= 0.0 and (not free or x - from >= JOINT):
			_joint(line[0] + along * (from + x - 0.5) * 0.5, id, across, other)
			from = x if free else -1.0
		x += 0.5


func _joint(at: Vector2, id: String, across: Vector2, other: String) -> void:
	at = at.snapped(Vector2(0.25, 0.25))
	# a number that follows from the place alone, so that it is the same whoever woke first
	var j := int((at.x - _size.position.x) * 4.0) * 65536 + int((at.y - _size.position.y) * 4.0) + 10
	if _joints.has(j):
		return
	_joints[j] = {"at": at, "in": {id: at + across, other: at - across}, "to": {}}
	_town.add_point(j, at)
	_town.long[j] = {}
	for p in [id, other]:
		var of_it: Array = _all[p].edge if _all[p].edge.size() > 0 else [PackedVector2Array(), []]
		var best := -1
		for i in of_it[0].size():
			if best < 0 or of_it[0][i].distance_squared_to(at) < of_it[0][best].distance_squared_to(at):
				best = i
		_joints[j].to[p] = best
		for o in _of_place[p]:
			var l: float = at.distance_to(_joints[o].at)
			var i: int = _joints[o].to[p]
			if best >= 0 and i >= 0 and i != best:
				l = maxf(l, of_it[1][best][i])
			if l < INF:
				_town.long[j][o] = l
				_town.long[o][j] = l
				_town.connect_points(j, o)
		_of_place[p].append(j)


## Who hangs together with this one, and which gates still lead into the open.
func _regroup(id: String) -> void:
	for one in [id] + _beside(id):
		_outer[one] = Array(_gates[one]).filter(func(p): return _open_beside(one, p))
	_group = {}
	for one in _all:
		if _group.has(one):
			continue
		var n := _group.size()
		var todo := [one]
		_group[one] = n
		while not todo.is_empty():
			for j in _of_place[todo.pop_back()]:
				for o in _joints[j].in:
					if not _group.has(o):
						_group[o] = n
						todo.append(o)


func _open_beside(id: String, gate: Vector2) -> bool:
	var r: Rect2 = _rects[id]
	for way in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		if not r.has_point(gate + way * 1.5) and place_at(gate + way * 1.5) == "":
			return true
	return false


## From a to b where both lie in places that hang together. Empty if there is no way.
func _through(a: Vector2, b: Vector2, p: String, q: String) -> PackedVector2Array:
	if clear(a, b):
		return PackedVector2Array([b])
	if p == q and _part_of(p, a) == _part_of(p, b):
		return _all[p]._path(a, b)
	const A := 1
	const B := 2
	_town.add_point(A, a)
	_town.add_point(B, b)
	_town.long[A] = {}
	_town.long[B] = {}
	for e in [[A, a, p], [B, b, q]]:
		var piece := _part_of(e[2], e[1])
		for j in _of_place[e[2]]:
			if _all[e[2]]._piece(_joints[j].in[e[2]]) == piece:
				var l: float = e[1].distance_to(_joints[j].at)
				_town.long[e[0]][j] = l
				_town.long[j][e[0]] = l
				_town.connect_points(e[0], j)
	var ids := _town.get_id_path(A, B)
	for e in [A, B]:
		for j in _town.long[e]:
			_town.long[j].erase(e)
		_town.long.erase(e)
		_town.remove_point(e)
	var out := PackedVector2Array()
	if ids.is_empty():
		return out
	var points := [a]
	for i in range(1, ids.size() - 1):
		points.append(_joints[ids[i]].at)
	points.append(b)
	var at := 0
	while at < points.size() - 1:
		var step := mini(points.size() - 1 - at, 8)
		while step > 1 and not clear(points[at], points[at + step]):
			step -= 1
		if step == 1 and not clear(points[at], points[at + 1]):
			var in_: String = p if at == 0 else q if at == points.size() - 2 else _both(ids[at], ids[at + 1])
			out.append_array(_all[in_]._path(points[at], points[at + 1]))
		out.append(points[at + step])
		at += step
	return out


func _both(j: int, o: int) -> String:
	for p in _joints[j].in:
		if _joints[o].in.has(p):
			return p
	return ""


func _part_of(p: String, at: Vector2) -> int:
	var g = _all[p]
	return g._piece(at if g.is_free(at) else g._free_beside(at))


## The squares of the net that lie wholly within, or with most of them if places touch, because a seam is no way.
func _inner(r: Rect2, touches: bool) -> Rect2i:
	var a := ((r.position - _size.position) / WIDE).ceil()
	var b := ((r.end - _size.position) / WIDE).floor()
	if touches:
		a = ((r.position - _size.position) / WIDE).round()
		b = ((r.end - _size.position) / WIDE).round()
	return Rect2i(Vector2i(a), Vector2i((b - a).max(Vector2.ZERO))).intersection(_net.region)


## Whoever is on the way through here looks for it anew: until now there was only grass.
func _anew(r: Rect2) -> void:
	for b in _g.bodies.values():
		if b.going and not b.car and (r.has_point(b.at) or r.has_point(b.goal) or _cut(b.at, b.goal, r).size() == 2):
			_g._plan(b, b.goal)


func place_at(at: Vector2) -> String:
	for id in _squares.get(Vector2i((at / SQUARE).floor()), []):
		if _rects[id].has_point(at):
			return id
	return ""


## The places that a line may go through.
func _along(a: Vector2, b: Vector2) -> Array:
	var from := Vector2i((a.min(b) / SQUARE).floor())
	var to := Vector2i((a.max(b) / SQUARE).floor())
	if (to.x - from.x + 1) * (to.y - from.y + 1) > 16:
		return _rects.keys()
	var out := []
	for x in range(from.x, to.x + 1):
		for z in range(from.y, to.y + 1):
			for id in _squares.get(Vector2i(x, z), []):
				if not id in out:
					out.append(id)
	return out


# ---------------------------------------------------------------- doors

func doors() -> Dictionary:
	var out := {}
	for g in _all.values():
		for id in g._doors:
			out[id] = g._doors[id].open
	return out


func door(id: String, open: bool) -> void:
	for p in _all:
		if _all[p]._doors.has(id):
			if _all[p]._doors[id].open != open:
				_all[p].door(id, open)
				_anew(_rects[p])
			return


func is_open(id: String) -> bool:
	return _all.values().any(func(g): return g.is_open(id))


func is_inside(at: Vector2) -> String:
	var p := place_at(at)
	return "" if p == "" else _all[p].is_inside(at)


# ---------------------------------------------------------------- cars that stand

func park(b) -> void:
	if _cars.has(b.id):
		return
	park_box(b.id, b.at, Vector2(float(b.look.get("long", 4.0)), float(b.look.get("wide", 1.8))) * 0.5, b.facing)


func park_box(id: String, at: Vector2, half: Vector2, facing: float) -> void:
	var p := place_at(at)
	var cells := PackedInt32Array()
	if p != "":
		cells = _all[p]._cells_of_box(at, half, facing, Vector2(0.2, 0.2))
		_all[p]._fill(cells, 1)
	_cars[id] = [p, cells, at, half + Vector2(0.2, 0.2), facing]


func _again(id: String) -> void:
	var c: Array = _cars[id]
	unpark(id)
	park_box(id, c[2], c[3] - Vector2(0.2, 0.2), c[4])


func unpark(id: String) -> void:
	if _cars.has(id):
		var c: Array = _cars[id]
		_cars.erase(id)
		if c[0] != "" and _all.has(c[0]):
			_all[c[0]]._fill(c[1], -1)


## The car in the open that somebody would walk through from a to b, or "".
func _car_between(a: Vector2, b: Vector2) -> String:
	for id in _cars:
		var c: Array = _cars[id]
		if c[0] == "" and Geometry2D.get_closest_point_to_segment(c[2], a, b).distance_squared_to(c[2]) < c[3].length_squared():
			var box := Rect2(-c[3], c[3] * 2.0)
			var p: Vector2 = (a - c[2]).rotated(-c[4])
			var q: Vector2 = (b - c[2]).rotated(-c[4])
			if box.has_point(q) or not box.has_point(p) and _cut(p, q, box).size() == 2:
				return id
	return ""


func _round_car(id: String, a: Vector2, b: Vector2) -> PackedVector2Array:
	var c: Array = _cars[id]
	var corners := []
	for k in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		corners.append(c[2] + (k * (c[3] + Vector2(0.5, 0.5))).rotated(c[4]))
	var best := PackedVector2Array()
	var least := INF
	for i in 4:
		for j in [i, (i + 1) % 4, (i + 3) % 4]:
			var long: float = a.distance_to(corners[i]) + corners[i].distance_to(corners[j]) + corners[j].distance_to(b)
			if long < least and clear(a, corners[i]) and clear(corners[j], b):
				least = long
				best = PackedVector2Array([corners[i], corners[j], b])
	return best


# ---------------------------------------------------------------- ways

func _dry(at: Vector2) -> bool:
	if not _size.has_point(at):
		return false
	return not _is_wet or _wet[int((at.y - _size.position.y) / WET) * _n.x + int((at.x - _size.position.x) / WET)] == 0


func is_free(at: Vector2) -> bool:
	var p := place_at(at)
	return _all[p].is_free(at) if p != "" else _dry(at) and _car_between(at, at) == ""


func clear(a: Vector2, b: Vector2) -> bool:
	for id in _along(a, b):
		var r: Rect2 = _rects[id]
		if r.has_point(a) and r.has_point(b):
			return _all[id].clear(a, b)
		var part := _cut(a, b, r)
		if part.size() == 2 and not _all[id].clear(part[0], part[1]):
			return false
	if not _size.has_point(b) or _car_between(a, b) != "":
		return false
	if _is_wet:
		var n := ceili(a.distance_to(b) / 2.0)
		for k in n + 1:
			if not _dry(a.lerp(b, float(k) / maxi(n, 1))):
				return false
	return true


## The part of a line that lies in a rectangle: two points, or none.
func _cut(a: Vector2, b: Vector2, r: Rect2) -> PackedVector2Array:
	r = r.grow(-0.01)
	var d := b - a
	var t0 := 0.0
	var t1 := 1.0
	for i in 2:
		if absf(d[i]) < 0.000001:
			if a[i] < r.position[i] or a[i] > r.end[i]:
				return PackedVector2Array()
			continue
		var u := (r.position[i] - a[i]) / d[i]
		var v := (r.end[i] - a[i]) / d[i]
		t0 = maxf(t0, minf(u, v))
		t1 = minf(t1, maxf(u, v))
	return PackedVector2Array([a + d * t0, a + d * t1]) if t0 <= t1 else PackedVector2Array()


## Where one leaves a place, or those that hang together with it, from `inside` on the way to `outside`. Vector2.INF if every way
## out is shut.
func _gate(id: String, inside: Vector2, outside: Vector2) -> Vector2:
	var piece := _part_of(id, inside)
	var alone: bool = _of_place[id].is_empty()
	if not alone and not _is_joined(id, piece) and not _outer[id].any(func(p): return _all[id]._piece(p) == piece):
		return Vector2.INF
	var best := Vector2.INF
	var least := INF
	for one in _outer:
		if one != id and (alone or _group[one] != _group[id]):
			continue
		for p in _outer[one]:
			var far: float = inside.distance_to(p) + p.distance_to(outside)
			if far < least and (one != id or _all[id]._piece(p) == piece):
				least = far
				best = p
	return best


## Whether one gets from this piece of a place into the next place.
func _is_joined(id: String, piece: int) -> bool:
	return _of_place[id].any(func(j): return _all[id]._piece(_joints[j].in[id]) == piece)


## Whether somebody in the open or in another place can get to `at` in place `q`.
func _can_reach(q: String, at: Vector2, from: Vector2) -> bool:
	return _all[q].is_free(at) and (_is_joined(q, _all[q]._piece(at)) or _gate(q, at, from) != Vector2.INF)


func nearest(from: Vector2, to: Vector2) -> Vector2:
	var p := place_at(from)
	var q := place_at(to)
	if q != "":
		if p == q:
			var here: Vector2 = _all[q].nearest(from, to)
			return to if here != to and not _of_place[q].is_empty() and _can_reach(q, to, from) and _is_joined(p, _part_of(p, from)) else here
		if _can_reach(q, to, from):
			return to
		var best := Vector2.INF
		for g in Array(_gates[q]) + _of_place[q].map(func(j): return _joints[j].in[q]):
			if best == Vector2.INF or g.distance_squared_to(from) < best.distance_squared_to(from):
				best = g
		return _all[q].nearest(best, to) if best != Vector2.INF else from
	if p != "" and _gate(p, from, to) == Vector2.INF:
		return _all[p].nearest(from, to.clamp(_rects[p].position + Vector2.ONE, _rects[p].end - Vector2.ONE))
	if is_free(to):
		return to
	for ring in range(1, 40):
		var found := Vector2.INF
		for k in 8 + ring * 2:
			var at := to + Vector2.from_angle(TAU * k / (8 + ring * 2)) * ring * (1.0 if ring < 8 else 4.0)
			if is_free(at) and (found == Vector2.INF or at.distance_squared_to(from) < found.distance_squared_to(from)):
				found = at
		if found != Vector2.INF:
			return found
	return from


func path(a: Vector2, b: Vector2) -> PackedVector2Array:
	var p := place_at(a)
	var q := place_at(b)
	if p != "" and p == q and (_of_place[p].is_empty() or _part_of(p, a) == _part_of(p, b)):
		return _all[p]._path(a, b)
	if clear(a, b):
		return PackedVector2Array([b])
	if p != "" and q != "" and _group[p] == _group[q]:
		var out_ := _through(a, b, p, q)
		return out_ if not out_.is_empty() else _all[p]._path(a, b.clamp(_rects[p].position + Vector2.ONE, _rects[p].end - Vector2.ONE))
	var out := PackedVector2Array()
	var from := a
	if p != "":
		from = _gate(p, a, b)
		if from == Vector2.INF:
			return _all[p]._path(a, b.clamp(_rects[p].position + Vector2.ONE, _rects[p].end - Vector2.ONE))
		out.append_array(_in_group(a, from, p))
	var to := b
	if q != "":
		to = _gate(q, b, from)
		if to == Vector2.INF:		# shut in there: as near as one gets
			b = nearest(from, b)
			to = _gate(q, b, from)
			if to == Vector2.INF:
				return out
	else:
		to = nearest(from, b)
	out.append_array(_over_land(from, to))
	if q != "" and out.size() > 0 and out[-1].distance_to(to) < 1.5:
		out.append_array(_in_group(to, b, place_at(to)))
	return out


func _in_group(a: Vector2, b: Vector2, p: String) -> PackedVector2Array:
	var q := place_at(b)
	return _all[p]._path(a, b) if p == q and _of_place[p].is_empty() else _through(a, b, p, q)


func _over_land(a: Vector2, b: Vector2) -> PackedVector2Array:
	if clear(a, b):
		return PackedVector2Array([b])
	var car := _car_between(a, b)
	if car != "":
		var way := _round_car(car, a, b)
		if not way.is_empty():
			return way
	var p := _net.get_point_path(_square(a), _square(b))
	if p.is_empty():
		return PackedVector2Array()
	# long straight pieces instead of a corner every few metres. Halved until it fits, so that a way over kilometres costs little
	var out := PackedVector2Array()
	var at := a
	var i := 0
	while i < p.size():
		var step := p.size() - 1 - i
		while step > 0 and not clear(at, p[i + step]):
			step /= 2
		at = p[i + step]
		out.append(at)
		i += step + 1
	if clear(at, b):
		if out.size() > 1 and clear(out[-2], b):
			out.remove_at(out.size() - 1)
		out.append(b)
	return out


## The square of the net for a point, or the next one beside it where one can walk.
func _square(at: Vector2) -> Vector2i:
	var c := Vector2i((at - _size.position) / WIDE).clamp(Vector2i.ZERO, _net.region.size - Vector2i.ONE)
	for ring in range(0, 12):
		var best := Vector2i(-1, -1)
		for z in range(-ring, ring + 1):
			for x in range(-ring, ring + 1):
				var o := c + Vector2i(x, z)
				if maxi(absi(x), absi(z)) == ring and _net.is_in_boundsv(o) and not _net.is_point_solid(o):
					if best.x < 0 or _net.get_point_position(o).distance_squared_to(at) < _net.get_point_position(best).distance_squared_to(at):
						best = o
		if best.x >= 0:
			return best
	return c


# ---------------------------------------------------------------- sight and rounds

func ray(a: Vector2, b: Vector2, what: int) -> bool:
	for id in _along(a, b):
		var r: Rect2 = _rects[id]
		if r.has_point(a) and r.has_point(b):
			return _all[id]._ray(a, b, what)
		var part := _cut(a, b, r)
		if part.size() == 2 and not _all[id]._ray(part[0], part[1], what):
			return false
	return true


func look_around(at: Vector2, angle: float, wide: float, far: float, rays: int) -> Dictionary:
	var out := {}
	for id in _rects:
		if not _rects[id].grow(far).has_point(at):
			continue
		var one: Dictionary = _all[id].look_around(at, angle, wide, far, rays)
		if out.is_empty():
			out = one
			continue
		for i in rays:
			out.distances[i] = minf(out.distances[i], one.distances[i])
	if out.is_empty():
		out = {"angles": PackedFloat32Array(), "distances": PackedFloat32Array()}
		out.angles.resize(rays)
		out.distances.resize(rays)
		out.distances.fill(far)
		for i in rays:
			out.angles[i] = angle - wide / 2.0 + wide / maxf(1.0, rays - 1) * i
	return out


## What nearest() remembers, for a save that goes on tick by tick.
func remembered() -> Dictionary:
	var out := {}
	for id in _all:
		out[id] = _all[id]._near.duplicate()
	return out


func remember(from: Dictionary) -> void:
	for id in _all:
		if from.get(id) is Dictionary:
			_all[id]._near = from[id]
