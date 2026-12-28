extends RefCounted
## The place without a picture: answers everything in docs/BODY.md, "Body", from a scene's data alone.
## Walking goes over a grid of half metres, sight and rounds go by rays against the walls themselves.

const CELL := 0.5
const BUCKET := 4.0         # metres. Walls are looked up by these squares, so a ray asks only what is near it
const WALL_ROOM := 0.4      # how far a cell's middle has to be from a wall to be walkable
const END_ROOM := 0.3       # the same past the end of a wall, so that a door of 1.2 m stays wide enough
const PROP_ROOM := 0.3
const PERSON := 0.62        # how close two standing people come to each other
const HIDES := 1
const STOPS := 2
const FLAT := ["lie", "fall", "down", "crawl", "sit"]      # nobody bumps into these


class OurBody:
	var id := ""
	var kind := ""
	var look := {}
	var at := Vector2.ZERO
	var facing := 0.0
	var act := "stand"
	var act_left := 0.0
	var going := false
	var goal := Vector2.ZERO        # what was asked for
	var speed := 0.0
	var path := PackedVector2Array()
	var step := 0
	var stuck := 0.0
	var tries := 0
	var turning := false
	var turn_to := 0.0
	var turn_speed := 0.0
	var car := false
	var solid := true
	var wheels                      # how a car moves (body_yard/wheels)
	var sits_in := ""
	var stands := 0.0               # a car: seconds without moving
	var cells := PackedInt32Array() # a car that stands is walked around: the cells it takes up
	var restless := 1.0             # seconds in which they still make room for others, though they stand


var wheels: GDScript = null     # lib.of("body_yard/wheels"), handed over before cars are put here
var scene := {}
var bodies := {}            # id -> OurBody

var _x0 := 0.0
var _z0 := 0.0
var _w := 0                 # cells
var _h := 0
var _full := PackedByteArray()      # how many things stand in a cell
var _part := PackedInt32Array()     # which closed off piece of land a cell belongs to, doors apart
var _grid: AStarGrid2D
var _doors := {}            # id -> {open, cells, seg, joins, part}
var _near := {}             # answers of nearest()
var _root := PackedInt32Array()     # pieces joined by open doors

# all walls as numbers: a, b, what they do
var _ax := PackedFloat32Array()
var _ay := PackedFloat32Array()
var _bx := PackedFloat32Array()
var _by := PackedFloat32Array()
var _does := PackedByteArray()
var _bw := 0
var _bh := 0
var _in_bucket: Array[PackedInt32Array] = []


func setup(s: Dictionary) -> void:
	scene = s
	bodies = {}
	_doors = {}
	var size: Array = s.size
	_x0 = floorf(size[0])
	_z0 = floorf(size[1])
	_w = int(ceilf((size[2] - _x0) / CELL))
	_h = int(ceilf((size[3] - _z0) / CELL))
	_full.resize(_w * _h)
	_full.fill(0)
	_bw = int(ceilf((size[2] - _x0) / BUCKET)) + 1
	_bh = int(ceilf((size[3] - _z0) / BUCKET)) + 1
	_in_bucket.clear()
	for i in _bw * _bh:
		_in_bucket.append(PackedInt32Array())
	_ax.clear(); _ay.clear(); _bx.clear(); _by.clear(); _does.clear()
	for w in s.get("walls", []):
		var a := _v(w.from)
		var b := _v(w.to)
		_fill(_cells_of_line(a, b), 1)
		var does := (HIDES if w.get("hides", true) else 0) | (STOPS if w.get("stops", true) else 0)
		if does:
			_add_line(a, b, does)
	for w in s.get("windows", []):
		# upstairs and painted ones change nothing on the ground
		if int(w.get("floor", 0)) == 0 and not w.get("shut", false):
			_fill(_cells_of_line(_v(w.from), _v(w.to)), 1)
	for p in s.get("props", []):
		if p.get("blocks", "none") == "none":
			continue
		var at := _v(p.at)
		var half := _v(p.size) / 2.0
		var turn := float(p.get("turn", 0.0))
		_fill(_cells_of_box(at, half, turn), 1)
		if p.blocks == "both":
			var c := []
			for k in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				c.append(at + (k * half).rotated(turn))
			for i in 4:
				_add_line(c[i], c[(i + 1) % 4], HIDES | STOPS)
	for d in s.get("doors", []):
		var cells := _cells_of_line(_v(d.from), _v(d.to))
		var seg := _add_line(_v(d.from), _v(d.to), 0)
		# where a wall already stands beside the door, its cells stay shut whatever the door does
		_doors[d.id] = {"open": true, "cells": cells, "seg": seg, "joins": [], "part": -1}
	_find_parts()
	_grid = AStarGrid2D.new()
	_grid.region = Rect2i(0, 0, _w, _h)
	_grid.cell_size = Vector2(CELL, CELL)
	_grid.offset = Vector2(_x0 + CELL / 2, _z0 + CELL / 2)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.update()
	for i in _full.size():
		if _full[i]:
			_grid.set_point_solid(Vector2i(i % _w, i / _w), true)
	for d in s.get("doors", []):
		door(d.id, d.get("open", false))


# ---------------------------------------------------------------- people

func put(id: String, kind: String, at: Vector2, facing_: float, look: Dictionary) -> void:
	var b := OurBody.new()
	b.id = id
	b.kind = kind
	b.at = at
	b.facing = facing_
	b.look = look
	b.car = kind == "car"
	b.solid = kind in ["hero", "infected", "person"]
	if b.car and wheels:
		b.wheels = wheels.new()
		b.wheels.setup(at, facing_, float(look.get("long", 4.0)))
		b.stands = 1.0
		_park(b)
	bodies[id] = b


func take(id: String) -> void:
	var b: OurBody = bodies.get(id)
	if b and b.car:
		_unpark(b)
	bodies.erase(id)


func where(id: String) -> Vector2:
	var b: OurBody = bodies.get(id)
	return b.at if b else Vector2.ZERO


func facing(id: String) -> float:
	var b: OurBody = bodies.get(id)
	return b.facing if b else 0.0


## Which movement somebody does now, for whoever draws them.
func acting(id: String) -> String:
	var b: OurBody = bodies.get(id)
	return b.act if b else ""


func act(id: String, movement: String, seconds: float) -> void:
	var b: OurBody = bodies.get(id)
	if b:
		b.act = movement
		b.act_left = seconds


func is_going(id: String) -> bool:
	var b: OurBody = bodies.get(id)
	return b != null and b.going


func stop(id: String) -> void:
	var b: OurBody = bodies.get(id)
	if b:
		b.going = false
		b.turning = false
		if b.wheels:
			b.wheels.halt()


## Holds until the next `go` to another place, or `stop`.
func turn(id: String, angle: float, per_second: float) -> void:
	var b: OurBody = bodies.get(id)
	if b:
		b.turning = true
		b.turn_to = angle
		b.turn_speed = per_second


func go(id: String, to: Vector2, speed: float) -> void:
	var b: OurBody = bodies.get(id)
	if not b:
		return
	b.speed = speed
	if b.going and b.goal.distance_squared_to(to) < 0.04:
		return
	b.turning = false
	b.tries = 0
	_plan(b, to)


func drive(id: String, points: Array, speed: float) -> void:
	var b: OurBody = bodies.get(id)
	if not b or points.is_empty():
		return
	if b.wheels:
		b.wheels.drive(points, speed)
		b.going = b.wheels.is_going()
		return
	b.path = PackedVector2Array()
	for p in points:
		b.path.append(p if p is Vector2 else _v(p))
	b.goal = b.path[-1]
	b.step = 0
	b.speed = speed
	b.going = true


## A car: the same points at another speed. `hard`: how strongly it may brake for it, metres a second each second.
func pace(id: String, speed: float, hard := 0.0) -> void:
	var b: OurBody = bodies.get(id)
	if b and b.wheels:
		b.wheels.pace(speed, hard)
	elif b:
		b.speed = speed


## A car: stands at once, as after a crash.
func halt(id: String) -> void:
	stop(id)


## Somebody sits in a car and goes where it goes. `car` "": gets out at `at`.
func seat(id: String, car: String, at: Vector2) -> void:
	var b: OurBody = bodies.get(id)
	if b:
		b.going = false
		b.turning = false
		b.sits_in = car
		b.solid = car == "" and b.kind in ["hero", "infected", "person"]
		b.at = at


## Walkers go around a car that stands. One that moves they have to watch out for themselves.
func _park(b: OurBody) -> void:
	if b.cells.is_empty():
		b.cells = _cells_of_box(b.at, Vector2(float(b.look.get("long", 4.0)), float(b.look.get("wide", 1.8))) * 0.5, b.facing, Vector2(0.2, 0.2))
		_fill(b.cells, 1)


func _unpark(b: OurBody) -> void:
	if not b.cells.is_empty():
		_fill(b.cells, -1)
		b.cells = PackedInt32Array()


## Sets somebody down elsewhere at once, for a push or a new beginning. Never into a wall.
func shove(id: String, by: Vector2) -> void:
	var b: OurBody = bodies.get(id)
	if not b:
		return
	var steps := maxi(1, int(ceilf(by.length() / 0.2)))
	for i in steps:
		if not _slide(b, by / steps):
			break


func tick(dt: float) -> void:
	var near := {}      # who stands in which square metre
	for id in bodies:
		var b: OurBody = bodies[id]
		if b.act_left > 0.0:
			b.act_left -= dt
		if b.sits_in != "" and bodies.has(b.sits_in):
			b.at = bodies[b.sits_in].at
			b.facing = bodies[b.sits_in].facing
		if b.solid and not b.act in FLAT:
			var k := int(floorf(b.at.x)) * 4096 + int(floorf(b.at.y))
			if near.has(k):
				near[k].append(b)
			else:
				near[k] = [b]
	for id in bodies:
		var b: OurBody = bodies[id]
		if b.turning:
			b.facing = _toward(b.facing, b.turn_to, b.turn_speed * dt)
			if not b.going and absf(angle_difference(b.facing, b.turn_to)) < 0.01:
				b.turning = false
		if b.going or b.car and b.wheels and b.stands < 1.0:
			if b.car:
				_roll(b, dt)
			else:
				_walk(b, dt)
				b.restless = 1.0
		if b.restless > 0.0 and b.solid and not b.act in FLAT:
			b.restless -= dt
			_make_room(b, near, dt)


func _walk(b: OurBody, dt: float) -> void:
	var left := b.speed * dt
	var before := b.at
	while left > 0.0001:
		var to := b.path[b.step] - b.at
		var far := to.length()
		if far <= left:
			b.at = b.path[b.step]
			left -= far
			b.step += 1
			if b.step >= b.path.size():
				b.going = false
				return
			# go straight for the farthest corner that can be reached from here
			for ahead in range(mini(b.step + 6, b.path.size() - 1), b.step, -1):
				if clear(b.at, b.path[ahead]):
					b.step = ahead
					break
			continue
		var dir := to / far
		if not b.turning:
			b.facing = _toward(b.facing, dir.angle(), 7.0 * dt)
		if not _slide(b, dir * left):
			break
		left = 0.0
	if before.distance_to(b.at) < b.speed * dt * 0.3:
		b.stuck += dt
		if b.stuck > 0.6:
			b.stuck = 0.0
			b.tries += 1
			if b.tries > 3 or b.at.distance_to(b.path[-1]) < 1.2:
				b.going = false
			else:
				_plan(b, b.goal)
	else:
		b.stuck = maxf(0.0, b.stuck - dt)


func _roll(b: OurBody, dt: float) -> void:
	if b.wheels:
		b.wheels.tick(dt)
		b.going = b.wheels.is_going()
		if absf(b.wheels.speed) > 0.001:
			b.stands = 0.0
			_unpark(b)
			b.at = b.wheels.at
			b.facing = b.wheels.facing
		else:
			b.stands += dt
			if b.stands > 0.6:
				_park(b)
		return
	var left := b.speed * dt
	while left > 0.0:
		var to := b.path[b.step] - b.at
		var far := to.length()
		if far > 0.05:
			b.facing = _toward(b.facing, to.angle(), 2.5 * dt)
		if far > left:
			b.at += to / far * left
			return
		b.at = b.path[b.step]
		left -= far
		b.step += 1
		if b.step >= b.path.size():
			b.going = false
			return


func _make_room(b: OurBody, near: Dictionary, dt: float) -> void:
	var cx := int(floorf(b.at.x))
	var cz := int(floorf(b.at.y))
	for x in range(cx - 1, cx + 2):
		for z in range(cz - 1, cz + 2):
			var there = near.get(x * 4096 + z)
			if there == null:
				continue
			for o: OurBody in there:
				if o == b:
					continue
				var d := b.at - o.at
				var far := d.length()
				if far < PERSON:
					# two on the same spot: the ids say who goes which way, never chance
					var away := d / far if far > 0.01 else Vector2.from_angle(float(b.id.hash() % 628) / 100.0)
					var push := minf(PERSON - far, 3.0 * dt)
					# a little to the side, too, or two who meet head on would stand there for ever
					_slide(b, away * push + away.orthogonal() * push * 0.5)
					_slide(o, -away * push * 0.5)
					o.restless = maxf(o.restless, 0.5)


## Moves by `d` unless something stands there, along the wall if only one direction is shut. False if nothing moved.
func _slide(b: OurBody, d: Vector2) -> bool:
	if is_free(b.at + d):
		b.at += d
		return true
	if not is_free(b.at):
		# somebody who got caught in a door or was set down in a wall may always walk out
		b.at += d
		return true
	if absf(d.x) > 0.0005 and is_free(b.at + Vector2(d.x, 0)):
		b.at.x += d.x
		return true
	if absf(d.y) > 0.0005 and is_free(b.at + Vector2(0, d.y)):
		b.at.y += d.y
		return true
	return false


func _plan(b: OurBody, to: Vector2) -> void:
	b.goal = to
	b.step = 0
	b.stuck = 0.0
	b.path = _path(b.at, to)
	b.going = b.path.size() > 0 and b.at.distance_to(b.path[-1]) > 0.05


# ---------------------------------------------------------------- ways

func is_free(at: Vector2) -> bool:
	var x := int((at.x - _x0) / CELL)
	var z := int((at.y - _z0) / CELL)
	return x >= 0 and z >= 0 and x < _w and z < _h and _full[z * _w + x] == 0


## Nothing in the way of somebody who walks straight from a to b.
func clear(a: Vector2, b: Vector2) -> bool:
	var d := b - a
	var n := int(ceilf(d.length() / 0.2))
	if n == 0:
		return is_free(b)
	d /= n
	var x := (a.x - _x0) / CELL
	var z := (a.y - _z0) / CELL
	var dx := d.x / CELL
	var dz := d.y / CELL
	for i in n:
		x += dx
		z += dz
		if x < 0.0 or z < 0.0 or x >= _w or z >= _h or _full[int(z) * _w + int(x)]:
			return false
	return true


func way(a: Vector2, b: Vector2) -> float:
	var p := _path(a, b)
	if p.is_empty() or p[-1].distance_to(b) > 1.5:
		return INF
	var long := 0.0
	var at := a
	var i := 0
	while i < p.size():
		for ahead in range(mini(i + 6, p.size() - 1), i, -1):
			if clear(at, p[ahead]):
				i = ahead
				break
		long += at.distance_to(p[i])
		at = p[i]
		i += 1
	return long


## The nearest place to `to` that can be reached from `from` as the doors stand now.
func nearest(from: Vector2, to: Vector2) -> Vector2:
	var mine := _piece(from)
	if is_free(to) and _piece(to) == mine:
		return to
	var cx := int((to.x - _x0) / CELL)
	var cz := int((to.y - _z0) / CELL)
	# asked again and again while somebody stands before a wall, so the answer is kept until a door moves
	var key := (cz * _w + cx) * 1024 + mine
	if _near.has(key):
		return _near[key] if _near[key].distance_to(to) < from.distance_to(to) else from
	var best := from
	var least := from.distance_squared_to(to)
	for ring in range(1, 60):
		if (ring - 1) * CELL * (ring - 1) * CELL > least:
			break
		for k in range(-ring, ring + 1):
			for c in [Vector2i(cx + k, cz - ring), Vector2i(cx + k, cz + ring), Vector2i(cx - ring, cz + k), Vector2i(cx + ring, cz + k)]:
				if c.x < 0 or c.y < 0 or c.x >= _w or c.y >= _h or _full[c.y * _w + c.x]:
					continue
				var at := _middle(c.x, c.y)
				var d := at.distance_squared_to(to)
				if d < least and _piece(at) == mine:
					least = d
					best = at
	_near[key] = best
	return best


func _path(a: Vector2, b: Vector2) -> PackedVector2Array:
	if clear(a, b):
		return PackedVector2Array([b])
	var from := a if is_free(a) else _free_beside(a)
	var to := nearest(from, b)
	if clear(from, to):
		return PackedVector2Array([to])
	var p := _grid.get_point_path(_cell(from), _cell(to))
	if p.size() > 0:
		p[-1] = to
	return p


func _free_beside(at: Vector2) -> Vector2:
	for ring in range(1, 8):
		for k in 16:
			var p := at + Vector2.from_angle(TAU * k / 16.0) * ring * 0.3
			if is_free(p):
				return p
	return at


func _cell(at: Vector2) -> Vector2i:
	return Vector2i(clampi(int((at.x - _x0) / CELL), 0, _w - 1), clampi(int((at.y - _z0) / CELL), 0, _h - 1))


func _middle(x: int, z: int) -> Vector2:
	return Vector2(_x0 + (x + 0.5) * CELL, _z0 + (z + 0.5) * CELL)


func _piece(at: Vector2) -> int:
	var c := _cell(at)
	var p := _part[c.y * _w + c.x]
	return _root[p] if p >= 0 else -1


## Which cells hang together with all doors shut. An open door then joins two pieces, so nobody ever has to search the
## whole town to learn that there is no way.
func _find_parts() -> void:
	_part.resize(_w * _h)
	_part.fill(-1)
	var n := 0
	var of_door := {}
	for id in _doors:
		_doors[id].part = n
		for c in _doors[id].cells:
			if _full[c] == 0:
				_part[c] = n
				of_door[c] = id
		n += 1
	for start in _part.size():
		if _part[start] != -1 or _full[start]:
			continue
		var todo := PackedInt32Array([start])
		_part[start] = n
		while todo.size() > 0:
			var c := todo[-1]
			todo.resize(todo.size() - 1)
			for o in [c - 1 if c % _w > 0 else -1, c + 1 if c % _w < _w - 1 else -1, c - _w, c + _w]:
				if o < 0 or o >= _part.size() or _full[o]:
					continue
				if _part[o] == -1:
					_part[o] = n
					todo.append(o)
		n += 1
	for c in of_door:
		var joins: Array = _doors[of_door[c]].joins
		for o in [c - 1, c + 1, c - _w, c + _w]:
			if o >= 0 and o < _part.size() and _part[o] >= 0 and not _part[o] in joins:
				joins.append(_part[o])
	_root.resize(n)
	_join()


func _join() -> void:
	_near = {}
	for i in _root.size():
		_root[i] = i
	var again := true
	while again:
		again = false
		for id in _doors:
			var d: Dictionary = _doors[id]
			if not d.open:
				continue
			var least: int = _root[d.part]
			for j in d.joins:
				least = mini(least, _root[j])
			for j in d.joins + [d.part]:
				if _root[j] != least:
					var old := _root[j]
					for i in _root.size():
						if _root[i] == old:
							_root[i] = least
					again = true


func door(id: String, open: bool) -> void:
	var d = _doors.get(id)
	if d == null or d.open == open:
		return
	d.open = open
	_fill(d.cells, -1 if open else 1)
	_does[d.seg] = 0 if open else HIDES | STOPS
	_join()
	# whoever is on the way may have to go round now, or can go through
	for b: OurBody in bodies.values():
		if b.going and not b.car:
			_plan(b, b.goal)


func is_open(id: String) -> bool:
	return _doors.has(id) and _doors[id].open


func is_inside(at: Vector2) -> String:
	for b in scene.get("buildings", []):
		var r: Array = b.rect
		if at.x >= r[0] and at.y >= r[1] and at.x <= r[0] + r[2] and at.y <= r[1] + r[3]:
			return b.id
	return ""


# ---------------------------------------------------------------- sight and rounds

func sees(a: Vector2, b: Vector2) -> bool:
	return _ray(a, b, HIDES)


func shot(a: Vector2, b: Vector2) -> bool:
	return _ray(a, b, STOPS)


func _ray(a: Vector2, b: Vector2, what: int) -> bool:
	var rx := b.x - a.x
	var ry := b.y - a.y
	var x := int((a.x - _x0) / BUCKET)
	var z := int((a.y - _z0) / BUCKET)
	var ex := int((b.x - _x0) / BUCKET)
	var ez := int((b.y - _z0) / BUCKET)
	var sx := 1 if rx > 0.0 else -1
	var sz := 1 if ry > 0.0 else -1
	var tx := INF
	var tz := INF
	var ux := INF
	var uz := INF
	if rx != 0.0:
		ux = absf(BUCKET / rx)
		tx = (_x0 + (x + (1 if sx > 0 else 0)) * BUCKET - a.x) / rx
	if ry != 0.0:
		uz = absf(BUCKET / ry)
		tz = (_z0 + (z + (1 if sz > 0 else 0)) * BUCKET - a.y) / ry
	var n := absi(ex - x) + absi(ez - z) + 1
	while n > 0:
		if x >= 0 and z >= 0 and x < _bw and z < _bh:
			for i in _in_bucket[z * _bw + x]:
				if not _does[i] & what:
					continue
				var qx := _ax[i] - a.x
				var qy := _ay[i] - a.y
				var wx := _bx[i] - _ax[i]
				var wy := _by[i] - _ay[i]
				var c := rx * wy - ry * wx
				if c == 0.0:
					continue
				var t := (qx * wy - qy * wx) / c
				if t < 0.0 or t > 1.0:
					continue
				var u := (qx * ry - qy * rx) / c
				if u >= 0.0 and u <= 1.0:
					return false
		n -= 1
		if tx < tz:
			tx += ux
			x += sx
		else:
			tz += uz
			z += sz
	return true


## What can be seen from a point: `rays` directions, evenly from `angle - wide / 2` to `angle + wide / 2`, and how far
## each one gets. The screen cuts its cone from this. For all around, `wide` is TAU.
func look_around(at: Vector2, angle: float, wide: float, far: float, rays := 360) -> Dictionary:
	var angles := PackedFloat32Array()
	var distances := PackedFloat32Array()
	angles.resize(rays)
	distances.resize(rays)
	distances.fill(far)
	var from := angle - wide / 2.0
	var per := wide / maxf(1.0, rays - 1)
	for i in rays:
		angles[i] = from + per * i
	var asked := {}
	var x0 := maxi(0, int((at.x - far - _x0) / BUCKET))
	var x1 := mini(_bw - 1, int((at.x + far - _x0) / BUCKET))
	var z0 := maxi(0, int((at.y - far - _z0) / BUCKET))
	var z1 := mini(_bh - 1, int((at.y + far - _z0) / BUCKET))
	for z in range(z0, z1 + 1):
		for x in range(x0, x1 + 1):
			for i in _in_bucket[z * _bw + x]:
				if asked.has(i) or not _does[i] & HIDES:
					continue
				asked[i] = true
				var ax := _ax[i] - at.x
				var ay := _ay[i] - at.y
				var wx := _bx[i] - _ax[i]
				var wy := _by[i] - _ay[i]
				var first := atan2(ay, ax)
				var turn := angle_difference(first, atan2(ay + wy, ax + wx))
				if turn < 0.0:
					first += turn
					turn = -turn
				# where this wall begins, counted in rays. It may also come once more a whole turn later
				var begin := fposmod(first - from, TAU)
				var top := ax * wy - ay * wx
				for round_ in 2:
					var r0 := maxi(0, int(ceilf(begin / per)))
					var r1 := mini(rays - 1, int(floorf((begin + turn) / per)))
					for k in range(r0, r1 + 1):
						var c := cos(angles[k]) * wy - sin(angles[k]) * wx
						if c != 0.0:
							var t := top / c
							if t > 0.0 and t < distances[k]:
								distances[k] = t
					begin -= TAU
	return {"angles": angles, "distances": distances}


# ---------------------------------------------------------------- building the grid

func _v(a) -> Vector2:
	return Vector2(a[0], a[1])


func _add_line(a: Vector2, b: Vector2, does: int) -> int:
	var i := _ax.size()
	_ax.append(a.x); _ay.append(a.y); _bx.append(b.x); _by.append(b.y)
	_does.append(does)
	# every square that the line touches, with a little room for lines that run along an edge
	var steps := int(ceilf(a.distance_to(b) / 1.0)) + 1
	var seen := {}
	for k in steps + 1:
		var p := a.lerp(b, float(k) / steps)
		for o in [Vector2(-0.01, -0.01), Vector2(0.01, -0.01), Vector2(-0.01, 0.01), Vector2(0.01, 0.01)]:
			var x := int((p.x + o.x - _x0) / BUCKET)
			var z := int((p.y + o.y - _z0) / BUCKET)
			if x >= 0 and z >= 0 and x < _bw and z < _bh:
				seen[z * _bw + x] = true
	for k in seen:
		_in_bucket[k].append(i)
	return i


func _fill(cells: PackedInt32Array, by: int) -> void:
	for c in cells:
		_full[c] += by
		if _grid:
			_grid.set_point_solid(Vector2i(c % _w, c / _w), _full[c] > 0)


func _cells_of_line(a: Vector2, b: Vector2) -> PackedInt32Array:
	var d := b - a
	return _cells_of_box((a + b) / 2.0, Vector2(d.length() / 2.0, 0.0), d.angle(), Vector2(END_ROOM, WALL_ROOM))


func _cells_of_box(at: Vector2, half: Vector2, turn_: float, room := Vector2(PROP_ROOM, PROP_ROOM)) -> PackedInt32Array:
	var out := PackedInt32Array()
	var reach := half.length() + 0.8
	var x0 := maxi(0, int((at.x - reach - _x0) / CELL))
	var x1 := mini(_w - 1, int((at.x + reach - _x0) / CELL))
	var z0 := maxi(0, int((at.y - reach - _z0) / CELL))
	var z1 := mini(_h - 1, int((at.y + reach - _z0) / CELL))
	var rx := half.x + room.x
	var ry := half.y + room.y
	for z in range(z0, z1 + 1):
		for x in range(x0, x1 + 1):
			var p := (_middle(x, z) - at).rotated(-turn_)
			if absf(p.x) < rx and absf(p.y) < ry:
				out.append(z * _w + x)
	return out


func _toward(a: float, b: float, most: float) -> float:
	var d := angle_difference(a, b)
	return wrapf(a + clampf(d, -most, most), -PI, PI)


# ---------------------------------------------------------------- a save in the middle (rules/keeping.gd)

## Who is where and on which way, as plain data. The land itself comes from the scene and isn't in it.
func save() -> Dictionary:
	# Answers kept for speed depend on who asked first. Whoever goes on playing and whoever loads begin without them, so both go the same way.
	_near = {}
	var list := []
	for id in bodies:
		var b: OurBody = bodies[id]
		var one := _fields(b)
		one.erase("cells")
		one["parked"] = not b.cells.is_empty()
		one["wheels"] = _fields(b.wheels) if b.wheels else null
		list.append(one)
	return {"bodies": list}


## Puts them back on this ground, which was set up from the same scene. "" or why not. The doors have to stand right before.
func load_state(from: Dictionary) -> String:
	if not from.get("bodies") is Array or from.bodies.size() > 4000:
		return "nobody stands anywhere"
	var made := {}
	var parked := []
	for one in from.bodies:
		var b := OurBody.new()
		if not one is Dictionary or not _fill_in(b, one) or b.id == "" or made.has(b.id) or not b.path.is_empty() and b.step not in range(b.path.size() + 1) or b.going and not b.car and b.step >= b.path.size():
			return "somebody can't stand like that"
		if one.get("wheels") is Dictionary and wheels:
			b.wheels = wheels.new()
			if not _fill_in(b.wheels, one.wheels) or not b.wheels.is_whole():
				return "a car can't drive like that"
		if absf(b.speed) > 60.0 or not is_finite(b.facing + b.turn_to + b.turn_speed) or not Rect2(_x0, _z0, _w * CELL, _h * CELL).grow(400.0).has_point(b.at):
			return "nobody is there, or as fast as that"
		if one.get("parked") is bool and one.parked and b.car:
			parked.append(b)
		made[b.id] = b
	for id in bodies.keys():
		take(id)
	bodies = made
	for b in parked:
		_park(b)
	_near = {}
	return ""


static func _fields(o: Object) -> Dictionary:
	var out := {}
	for v in o.get_property_list():
		if v.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var x = o.get(v.name)
			if not x is Object:
				out[v.name] = x.duplicate(true) if x is Dictionary or x is Array else x
	return out


## Only what the object has, and only of the same kind.
static func _fill_in(o: Object, from: Dictionary) -> bool:
	for v in o.get_property_list():
		if v.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and v.name != "wheels" and v.name != "cells":
			if typeof(from.get(v.name)) != typeof(o.get(v.name)):
				return false
			o.set(v.name, from[v.name])
	return true
