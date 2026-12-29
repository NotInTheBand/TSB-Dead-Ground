extends RefCounted
## The place without a picture: answers everything in docs/BODY.md, "Body", from a scene's data alone.
## Walking goes over a grid of half metres, sight and rounds go by rays against the walls themselves.

const CELL := 0.5
const WIDE := 4             # cells. A long way is found in squares of two metres first: a sixteenth of the work
const LONG := 150.0         # metres. From here on a way is a long one. People in a town keep to their pavements that way
const RINGS := 59           # cells, all around, in which `nearest` looks
const BEFORE := 16.0        # metres at both ends of a long way that are found cell by cell
const WORK := 250           # cells of ways in one tick. Whoever asks after that finds theirs in the next one
const PIECE := 8            # cells. For each square of this size it is noted which pieces of land lie in it, once somebody asks
const BUCKET := 4.0         # metres. Walls are looked up by these squares, so a ray asks only what is near it
const WALL_ROOM := 0.4      # how far a cell's middle has to be from a wall to be walkable
const END_ROOM := 0.3       # the same past the end of a wall, so that a door of 1.2 m stays wide enough
const PROP_ROOM := 0.3
const DOOR_FAR := 200.0      # who is further from a door looks for another way only once it is in theirs
const CORNER := 1.5         # metres. So near a corner of the way they go on to the next one if they can walk there
const ROUGHLY := 0.25        # of the way that is left: so far off may a place be that somebody goes to, with `by_turns`, as long as
const ROUGHLY_FROM := 15.0  # it is further than this
const PERSON := 0.62        # how close two standing people come to each other
const HIDES := 1
const STOPS := 2
const TURNS := 7.0          # radians a second, while walking
const TURNS_DEAD := 3.5     # the same for those who got up again: heavy, and to be read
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
	var waits := false              # for its way, which is found in the next tick
	var aimed := Vector2.INF        # where the way leads that is walked now, only with `by_turns`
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


## Another way to look for ways, for hundreds. It leads the infected a little differently, so a game goes on otherwise than without: off
## until it was tried. Set it before `setup`, which then takes half as long again. Their long ways are found from square to square (hops.gd), `way` only says about how far it is, nobody begins anew
## because the one they are after took a few steps, and whoever has to wait walks on along the old way.
var by_turns := false

static var library              # lib.gd, which puts itself here
var wheels: GDScript = null     # lib.of("body_yard/wheels"), handed over before cars are put here
var scene := {}
var bodies := {}            # id -> OurBody
var edge := []              # patches.gd, border(): only for a place that touches others
var far                     # body_yard/patches.gd, only for a scene with a "land": then all about walls and ways is asked there

var _x0 := 0.0
var _z0 := 0.0
var _w := 0                 # cells
var _h := 0
var _full := PackedByteArray()      # how many things stand in a cell
var _part := PackedInt32Array()     # which closed off piece of land a cell belongs to, doors apart
var _grid: AStarGrid2D
var _wide: AStarGrid2D              # the same land in squares of WIDE cells, for long ways
var _taken := PackedInt32Array()    # how many cells of such a square something stands in
var _ww := 0
var _work := 0                      # cells of ways found in this tick
var _hops = null                    # hops.gd, once somebody asks with `by_turns`
var _doors := {}            # id -> {open, cells, seg, joins, part}
var _near := {}             # answers of nearest()
var _root := PackedInt32Array()     # pieces joined by open doors
var _lies := {}                     # square of PIECE cells -> which numbers of _part lie in it
var _mine := {}                     # number of _root -> for each number of _part whether it belongs to it
var _here := {}                     # the same -> for each square of PIECE whether some of it lies there: 0 not asked yet, 1 no, 2 yes
var _houses: Array[Array] = []      # for each square of BUCKET: the buildings that reach into it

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
	if s.has("land"):
		far = library.of("body_yard/patches").new()
		far.setup(self, s)
		return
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
		_doors[d.id] = {"open": true, "cells": cells, "seg": seg, "joins": [], "part": -1, "hides": d.get("hides", true)}
	_find_parts()
	_find_houses()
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
	_make_wide()
	_hops = null
	for d in s.get("doors", []):
		door(d.id, d.get("open", false))
	by_turns = by_turns and library != null
	if by_turns:
		_net()


# ---------------------------------------------------------------- places of a land (rules/places.gd)

## The ground of one place, on whatever core.
func make_ready(place: Dictionary) -> Object:
	var out = get_script().new()
	out.by_turns = by_turns
	out.setup(place)
	if place.get("touches", false):
		out.edge = library.of("body_yard/patches").border(out)
	return out


func wake(id: String, ready: Object) -> void:
	far.add(id, ready)


func sleep(id: String) -> void:
	far.drop(id)


# ---------------------------------------------------------------- people

func put(id: String, kind: String, at: Vector2, facing_: float, look: Dictionary) -> void:
	var b := OurBody.new()
	b.id = id
	b.kind = kind
	b.at = at
	b.facing = facing_
	b.look = look.duplicate()      # theirs may change later, and nothing here may hang on somebody else's data
	b.car = kind == "car"
	b.solid = kind in ["hero", "infected", "person", "soldier"]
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
## Lets go of the last `turn`: whoever walks looks where the way goes.
func look_ahead(id: String) -> void:
	if bodies.has(id):
		bodies[id].turning = false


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
	if by_turns and b.going and not b.waits and b.kind == "infected":
		var far_ := b.at.distance_to(to)
		if far_ > ROUGHLY_FROM and b.aimed.distance_to(to) < far_ * ROUGHLY:
			b.goal = to          # nearly the same place: they look again at the end of this way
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
		b.solid = car == "" and b.kind in ["hero", "infected", "person", "soldier"]
		b.at = at


## Walkers go around a car that stands. One that moves they have to watch out for themselves.
func _park(b: OurBody) -> void:
	if far:
		far.park(b)
		return
	if b.cells.is_empty():
		b.cells = _cells_of_box(b.at, Vector2(float(b.look.get("long", 4.0)), float(b.look.get("wide", 1.8))) * 0.5, b.facing, Vector2(0.2, 0.2))
		_fill(b.cells, 1)


func _unpark(b: OurBody) -> void:
	if far:
		far.unpark(b.id)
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
	rest()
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
	if b.waits:
		_plan(b, b.goal)
		if not b.going or b.waits and (not _in_turn(b) or b.step >= b.path.size()):
			return
	if _in_turn(b) and b.step < b.path.size() - 1 and b.at.distance_squared_to(b.path[b.step]) < CORNER * CORNER and clear(b.at, b.path[b.step + 1]):
		b.step += 1          # a crowd shares its corners, and nobody has to stand on the very same spot first
	var left := b.speed * dt
	var before := b.at
	var far_enough := left
	while left > 0.0001:
		var to := b.path[b.step] - b.at
		var far := to.length()
		if far <= left:
			b.at = b.path[b.step]
			left -= far
			b.step += 1
			if b.step >= b.path.size():
				b.going = _in_turn(b) and (b.waits or b.kind == "infected" and b.aimed.distance_to(b.goal) > 0.5)      # it moved on meanwhile
				if b.going and not b.waits:
					_plan(b, b.goal)
				return
			# go straight for the farthest corner that can be reached from here
			for ahead in range(mini(b.step + 6, b.path.size() - 1), b.step, -1):
				if clear(b.at, b.path[ahead]):
					b.step = ahead
					break
			continue
		var dir := to / far
		if not b.turning:
			b.facing = _toward(b.facing, dir.angle(), (TURNS_DEAD if b.kind == "infected" else TURNS) * dt)
			# the feet follow the shoulders, nobody dead walks sideways
			var off := absf(angle_difference(b.facing, dir.angle())) if b.kind == "infected" else 0.0
			if off > 0.8:
				left *= clampf(1.5 - off, 0.1, 1.0)
				far_enough = left
		if not _slide(b, dir * left):
			break
		left = 0.0
	if before.distance_to(b.at) < far_enough * 0.3:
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
					var on := _heads(b)
					# a little to the side, too, but only for whoever walks right into somebody who isn't going the same way: two who
					# meet would stand there for ever, and a whole crowd that does it turns like a wheel
					var beside := push * 0.5 if b.kind != "infected" and o.kind != "infected" or on.dot(away) < -0.7 and _heads(o).dot(on) < 0.5 else 0.0
					# those who got up again don't carry off a player who stands there. They stop in front of them
					var stands := b.kind == "infected" and o.kind == "hero" and not o.going
					if o.kind == "infected" and b.kind == "hero" and not b.going and _slide(o, -away * push):
						o.restless = maxf(o.restless, 0.5)
						continue
					if _slide(b, away * push + away.orthogonal() * beside) and stands:
						continue
					_slide(o, -away * push * 0.5)
					o.restless = maxf(o.restless, 0.5)


## Which way somebody wants to walk now, nothing if they stand.
func _heads(b: OurBody) -> Vector2:
	return (b.path[b.step] - b.at).normalized() if b.going and b.step < b.path.size() else Vector2.ZERO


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


## Whose ways are found with `by_turns`. Players and townspeople, whose streets were tried as they are, keep theirs.
func _in_turn(b: OurBody) -> bool:
	return by_turns and (b.kind == "infected" or b.kind == "soldier")


func _plan(b: OurBody, to: Vector2) -> void:
	b.goal = to
	b.stuck = 0.0
	b.waits = is_busy() and not clear(b.at, to)
	if b.waits and _in_turn(b) and b.going and not b.path.is_empty():
		return               # the old way will do meanwhile
	b.step = 0
	b.aimed = to
	if b.waits:
		b.path = PackedVector2Array([b.at])
		b.going = true
		return
	b.path = _path(b.at, to, _in_turn(b))
	# a way begins in the middle of the cell one stands in. Whoever is given a new one again and again would be pulled back there each time
	# (not for townspeople: they get a new way only now and then, and their streets were tried with their steps as they are)
	for ahead in range(mini(6, b.path.size() - 1) if b.kind != "person" else 0, 0, -1):
		if clear(b.at, b.path[ahead]):
			b.step = ahead
			break
	b.going = b.path.size() > 0 and b.at.distance_to(b.path[-1]) > 0.05


# ---------------------------------------------------------------- saving in the middle (rules/keeping.gd)

func save() -> Dictionary:
	var out := {"doors": {}, "near": _near.duplicate(), "bodies": []}
	for id in _doors:
		out.doors[id] = _doors[id].open
	if far:
		out.doors = far.doors()
		out.near = far.remembered()
	for b in bodies.values():
		var e := _fields(b)
		e.wheels = _fields(b.wheels) if b.wheels else {}
		out.bodies.append(e)
	return out


func unfit(from) -> String:
	var shape = library.of("rules/shape")
	var now := save()
	var no: String = shape.wrong(from, now, ["bodies"])
	# in a land they stand in the order in which its places woke up
	if no == "" and (from.doors.size() != now.doors.size() or not now.doors.has_all(from.doors.keys()) or not from.doors.values().all(func(x): return x is bool) or from.bodies.size() > 3000):
		no = "other doors"
	var like := _fields(OurBody.new())
	like.wheels = {}
	like.erase("aimed")          # not in saves from before 29 December 2026
	var rolls := _fields(wheels.new()) if wheels else {}
	for e in from.bodies if no == "" else []:
		no = shape.wrong(e, like) if not e is Dictionary or e.get("aimed", Vector2.INF) is Vector2 else "an aim that can't be"
		if no == "" and [e.wheels, e.cells, e.path, e.step, e.going, e.car].has(null):
			no = "a field without anything in it"
		if no == "" and not e.wheels.is_empty():
			no = shape.wrong(e.wheels, rolls)
			if no == "" and not e.wheels._points.is_empty() and (e.wheels._points.size() != e.wheels._far.size() or e.wheels._seg < 0 or e.wheels._seg > e.wheels._points.size()):
				no = "a way that can't be"
		if no == "" and (e.step < 0 or e.going and not e.car and e.step >= e.path.size() or not Array(e.cells).all(func(c): return c >= 0 and c < _full.size())):
			no = "a step that can't be"
		if no != "":
			break
	return no


func load(from: Dictionary) -> void:
	for id in bodies.keys():
		take(id)
	for id in from.doors:
		door(id, from.doors[id])
	for e in from.bodies:
		var b := OurBody.new()
		for k in e:
			if k != "wheels" and k in b:
				b.set(k, e[k])
		if not e.wheels.is_empty() and wheels:
			b.wheels = wheels.new()
			for k in e.wheels:
				if k in b.wheels:
					b.wheels.set(k, e.wheels[k])
		_fill(b.cells, 1)
		bodies[b.id] = b
		if far and b.car and b.stands > 0.6:
			far.park(b)
	_near = from.near
	if far:
		far.remember(from.near)


func _fields(o: Object) -> Dictionary:
	var out := {}
	for v in o.get_property_list():
		if v.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var x = o.get(v.name)
			out[v.name] = x.duplicate(true) if x is Dictionary or x is Array else x
	return out


# ---------------------------------------------------------------- ways

func is_free(at: Vector2) -> bool:
	if far:
		return far.is_free(at)
	var x := int((at.x - _x0) / CELL)
	var z := int((at.y - _z0) / CELL)
	return x >= 0 and z >= 0 and x < _w and z < _h and _full[z * _w + x] == 0


## Nothing in the way of somebody who walks straight from a to b.
func clear(a: Vector2, b: Vector2) -> bool:
	if far:
		return far.clear(a, b)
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
	if by_turns and not far:
		return _about(a, b)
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


func _about(a: Vector2, b: Vector2) -> float:
	if clear(a, b):
		return a.distance_to(b)
	var from := a if is_free(a) else _free_beside(a)
	var to := nearest(from, b)
	if to.distance_to(b) > 1.5 or _piece(from) < 0:
		return INF
	return a.distance_to(from) + _net().long(self, _cell(from), _cell(to)) + to.distance_to(b)


func _net():
	if _hops == null:
		_hops = library.of("body_yard/hops").new()
		_hops.setup(self)
	return _hops


## The nearest place to `to` that can be reached from `from` as the doors stand now.
func nearest(from: Vector2, to: Vector2) -> Vector2:
	if far:
		return far.nearest(from, to)
	var mine := _piece(from)
	if is_free(to) and _piece(to) == mine:
		return to
	var cx := int((to.x - _x0) / CELL)
	var cz := int((to.y - _z0) / CELL)
	# asked again and again while somebody stands before a wall, so the answer is kept until a door moves
	var key := (cz * _w + cx) * 1024 + mine
	if _near.has(key):
		return _near[key] if _near[key].distance_to(to) < from.distance_to(to) else from
	if mine < 0:
		_near[key] = from
		return from
	if not _mine.has(mine):
		var all := PackedByteArray()
		all.resize(_root.size())
		for n in _root.size():
			all[n] = 1 if _root[n] == mine else 0
		_mine[mine] = all
	var mine_too: PackedByteArray = _mine[mine]
	var best := from
	var least := from.distance_squared_to(to)
	# everything here is written for speed: it once took 13 ms
	for ring in range(1, RINGS + 1):
		if ring > PIECE and best == from:
			best = _by_squares(mine, mine_too, from, to)
			break
		if (ring - 1) * CELL * (ring - 1) * CELL > least:
			break
		# four sides of a square: where each begins, which way it goes, and only the cells that lie on the map
		for side in 4:
			var level := cz - ring if side == 0 else cz + ring if side == 1 else cx - ring if side == 2 else cx + ring
			var lies := side < 2
			if level < 0 or level >= (_h if lies else _w):
				continue
			var middle := cx if lies else cz
			var low := maxi(-ring, -middle)
			var high := mini(ring, (_w if lies else _h) - 1 - middle)
			var by := 1 if lies else _w
			var c := level * _w + middle + low if lies else (middle + low) * _w + level
			for k in range(low, high + 1):
				var p := _part[c]
				if p >= 0 and mine_too[p] and _full[c] == 0:
					var d := to.distance_squared_to(Vector2(_x0 + (c % _w + 0.5) * CELL, _z0 + (c / _w + 0.5) * CELL))
					if d < least:
						least = d
						best = _middle(c % _w, c / _w)
				c += by
	_near[key] = best
	return best


## The same when nothing is near, such as for somebody in a yard with its gate shut: by whole squares, because the cells round about
## are thousands. Of two that are as near it takes the one that the search from ring to ring meets first.
func _by_squares(piece: int, mine: PackedByteArray, from: Vector2, to: Vector2) -> Vector2:
	var cx := int((to.x - _x0) / CELL)
	var cz := int((to.y - _z0) / CELL)
	var tx := (to.x - _x0) / CELL - 0.5
	var tz := (to.y - _z0) / CELL - 0.5
	var wide := ceili(float(_w) / PIECE)
	if not _here.has(piece):
		var none := PackedByteArray()
		none.resize(wide * ceili(float(_h) / PIECE))
		_here[piece] = none
	var here: PackedByteArray = _here[piece]
	var x0 := maxi(cx - RINGS, 0)
	var x1 := mini(cx + RINGS, _w - 1)
	var z0 := maxi(cz - RINGS, 0)
	var z1 := mini(cz + RINGS, _h - 1)
	var best := from
	var least := from.distance_squared_to(to)
	var turn := 1 << 30
	var qx := clampi(cx, 0, _w - 1) / PIECE
	var qz := clampi(cz, 0, _h - 1) / PIECE
	for far in RINGS / PIECE + 2:
		# whatever lies in this ring of squares is at least so far away
		var gap := (far - 1) * PIECE * CELL
		if gap > 0.0 and gap * gap > least:
			break
		for z in range(maxi(qz - far, z0 / PIECE), mini(qz + far, z1 / PIECE) + 1):
			var edge := z == qz - far or z == qz + far
			for x in range(qx - far, qx + far + 1, 1 if edge or far == 0 else 2 * far):
				if x < x0 / PIECE or x > x1 / PIECE or here[z * wide + x] == 1:
					continue
				if here[z * wide + x] == 0:
					if not _lies.has(z * wide + x):
						_lies[z * wide + x] = _pieces_in(x, z)
					var ours := 1
					for p: int in _lies[z * wide + x]:
						ours = 2 if mine[p] else ours
					here[z * wide + x] = ours
					if ours == 1:
						continue
				var dx := maxf(0.0, maxf(x * PIECE - tx, tx - x * PIECE - PIECE + 1))
				var dz := maxf(0.0, maxf(z * PIECE - tz, tz - z * PIECE - PIECE + 1))
				if (dx * dx + dz * dz) * CELL * CELL * 0.999 - 0.001 > least:        # a little less, because numbers aren't exact
					continue
				for j in range(maxi(z * PIECE, z0), mini(z * PIECE + PIECE - 1, z1) + 1):
					for i in range(maxi(x * PIECE, x0), mini(x * PIECE + PIECE - 1, x1) + 1):
						var p := _part[j * _w + i]
						if p < 0 or not mine[p] or _full[j * _w + i]:
							continue
						var d := to.distance_squared_to(Vector2(_x0 + (i + 0.5) * CELL, _z0 + (j + 0.5) * CELL))
						if d > least:
							continue
						var ring := maxi(absi(i - cx), absi(j - cz))
						var side := 0 if j == cz - ring else 1 if j == cz + ring else 2 if i == cx - ring else 3
						var k := ring * 1024 + side * 256 + (i - cx if side < 2 else j - cz) + 128
						if d < least or k < turn and turn < 1 << 30:
							least = d
							turn = k
							best = _middle(i, j)
	return best


func _pieces_in(x: int, z: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for j in range(z * PIECE, mini(z * PIECE + PIECE, _h)):
		var from := j * _w + x * PIECE
		var to := mini(from + PIECE, j * _w + _w)
		if _part.slice(from, to).count(_part[from]) == to - from:
			to = from + 1
		for c in range(from, to):
			if _part[c] >= 0 and not _part[c] in out:
				out.append(_part[c])
	return out


## Enough ways for this tick. `rest`: the next one begins.
func is_busy() -> bool:
	return _work > WORK


func rest() -> void:
	_work = 0


func _path(a: Vector2, b: Vector2, by_squares := by_turns) -> PackedVector2Array:
	if far:
		var through: PackedVector2Array = far.path(a, b)
		if by_turns:
			_work += 10 + through.size()       # without, nobody ever waits in a city
		return through
	if clear(a, b):
		return PackedVector2Array([b])
	var from := a if is_free(a) else _free_beside(a)
	var to := nearest(from, b)
	if clear(from, to):
		return PackedVector2Array([to])
	if by_squares:
		var over: PackedVector2Array = _net().path(self, _cell(from), _cell(to))
		_work += 10 + over.size()
		if over.size() > 0:
			over[-1] = to
		return over
	if from.distance_squared_to(to) > LONG * LONG:
		var far := _long_path(from, to)
		if not far.is_empty():
			return far
	var p := _grid.get_point_path(_cell(from), _cell(to))
	_work += p.size()
	if p.size() > 0:
		p[-1] = to
	return p


## A long way: over free squares, and cell by cell near both ends, where doors and narrow places are. Empty where only
## a narrow place leads there, or where the squares lead far around, because a gap they don't know may be shorter.
func _long_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	var a := _free_square(from)
	var b := _free_square(to)
	if a.x < 0 or b.x < 0:
		return PackedVector2Array()
	var way_ := _wide.get_point_path(a, b)
	if way_.size() < 3:
		return PackedVector2Array()
	var long := 0.0
	for i in way_.size() - 1:
		long += way_[i].distance_to(way_[i + 1])
	if long > from.distance_to(to) * 1.6 + 30.0:
		return PackedVector2Array()
	var first := 0
	while first < way_.size() - 1 and way_[first].distance_to(from) < BEFORE:
		first += 1
	var last := way_.size() - 1
	while last > first and way_[last].distance_to(to) < BEFORE:
		last -= 1
	var out := _grid.get_point_path(_cell(from), _cell(way_[first]))
	var end := _grid.get_point_path(_cell(way_[last]), _cell(to))
	if out.is_empty() or end.is_empty():
		return PackedVector2Array()
	out.append_array(way_.slice(first + 1, last))
	out.append_array(end)
	out[-1] = to
	_work += out.size()
	return out


func _free_square(at: Vector2) -> Vector2i:
	var c := _cell(at) / WIDE
	var mine := _piece(at)
	for ring in 5:
		var best := Vector2i(-1, -1)
		var least := INF
		for x in range(-ring, ring + 1):
			for z in range(-ring, ring + 1):
				var q := c + Vector2i(x, z)
				if maxi(absi(x), absi(z)) == ring and _wide.is_in_boundsv(q) and not _wide.is_point_solid(q) and _piece(_wide.get_point_position(q)) == mine:
					var d := _wide.get_point_position(q).distance_squared_to(at)
					if d < least:
						least = d
						best = q
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)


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
	_lies = {}
	for id in _doors:
		_doors[id].part = n
		for c in _doors[id].cells:
			if _full[c] == 0:
				_part[c] = n
				of_door[c] = id
		n += 1
	n = _find_open(n)
	for c in of_door:
		var joins: Array = _doors[of_door[c]].joins
		for o in [c - 1, c + 1, c - _w, c + _w]:
			if o >= 0 and o < _part.size() and _part[o] >= 0 and not _part[o] in joins:
				joins.append(_part[o])
	_root.resize(n)
	_join()


## Numbers the pieces of open land from `n` on, and gives the next free number. By runs of free cells in each row instead of cell
## by cell, because the land of a drive has four million of them, nearly all in one piece.
func _find_open(n: int) -> int:
	const MANY := 32
	var from := PackedInt32Array()		# for each run: its first cell, the one behind its last, and to which run it belongs
	var to := PackedInt32Array()
	var root := PackedInt32Array()
	var above := 0						# the first run of the row before
	for z in _h:
		var row := z * _w
		var first := from.size()
		var begins := -1
		var x := 0
		while x < _w:
			var c := row + x
			if x + MANY <= _w and _full.slice(c, c + MANY).count(0) == MANY and _part.slice(c, c + MANY).count(-1) == MANY:
				if begins < 0:
					begins = c
				x += MANY
				continue
			for k in range(c, mini(c + MANY, row + _w)):
				if _full[k] == 0 and _part[k] == -1:
					if begins < 0:
						begins = k
				elif begins >= 0:
					from.append(begins)
					to.append(k)
					root.append(root.size())
					begins = -1
			x += MANY
		if begins >= 0:
			from.append(begins)
			to.append(row + _w)
			root.append(root.size())
		var i := above
		var j := first
		while i < first and j < from.size():
			if from[i] + _w < to[j] and from[j] < to[i] + _w:
				var a := _root_of(root, i)
				var b := _root_of(root, j)
				root[maxi(a, b)] = mini(a, b)
			if to[i] + _w < to[j]:
				i += 1
			else:
				j += 1
		above = first
	var much := {}
	for i in from.size():
		root[i] = _root_of(root, i)
		much[root[i]] = much.get(root[i], 0) + to[i] - from[i]
	var largest := -1
	var number := {}
	for r in much:
		number[r] = n
		n += 1
		if largest < 0 or much[r] > much[largest]:
			largest = r
	if largest < 0:
		return n
	# everything as the largest piece, then what isn't: that is far less to write
	var doors := {}
	for id in _doors:
		for c in _doors[id].cells:
			doors[c] = _part[c]
	_part.fill(number[largest])
	for row in _h:
		var c := row * _w
		var end := c + _w
		while c < end:
			var k := mini(c + MANY, end)
			if _full.slice(c, k).count(0) < k - c:
				for o in range(c, k):
					if _full[o]:
						_part[o] = -1
			c = k
	for c in doors:
		_part[c] = doors[c]
	for i in from.size():
		if root[i] != largest:
			for c in range(from[i], to[i]):
				_part[c] = number[root[i]]
	return n


static func _root_of(root: PackedInt32Array, i: int) -> int:
	while root[i] != i:
		i = root[i]
	return i


func _join() -> void:
	_near = {}
	_mine = {}
	_here = {}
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
	if far:
		far.door(id, open)
		return
	var d = _doors.get(id)
	if d == null or d.open == open:
		return
	d.open = open
	_fill(d.cells, -1 if open else 1)
	_does[d.seg] = 0 if open or not d.hides else HIDES | STOPS
	_join()
	# whoever is on the way may have to go round now, or can go through
	var at := Vector2((_ax[d.seg] + _bx[d.seg]) * 0.5, (_ay[d.seg] + _by[d.seg]) * 0.5)
	for b: OurBody in bodies.values():
		if b.going and not b.car and b.at.distance_to(at) < DOOR_FAR:
			_plan(b, b.goal)


func is_open(id: String) -> bool:
	if far:
		return far.is_open(id)
	return _doors.has(id) and _doors[id].open


func is_inside(at: Vector2) -> String:
	if far:
		return far.is_inside(at)
	if _houses.is_empty():
		return ""
	for b in _houses[clampi(int((at.y - _z0) / BUCKET), 0, _bh - 1) * _bw + clampi(int((at.x - _x0) / BUCKET), 0, _bw - 1)]:
		if at.x >= b[0] and at.y >= b[1] and at.x <= b[2] and at.y <= b[3]:
			return b[4]
	return ""


func _find_houses() -> void:
	_houses.clear()
	for i in _bw * _bh if not scene.get("buildings", []).is_empty() else 0:
		_houses.append([])
	for b in scene.get("buildings", []):
		var r: Array = b.rect
		var one := [r[0], r[1], r[0] + r[2], r[1] + r[3], b.id]
		for z in range(clampi(int((one[1] - _z0) / BUCKET) - 1, 0, _bh - 1), clampi(int((one[3] - _z0) / BUCKET) + 1, 0, _bh - 1) + 1):
			for x in range(clampi(int((one[0] - _x0) / BUCKET) - 1, 0, _bw - 1), clampi(int((one[2] - _x0) / BUCKET) + 1, 0, _bw - 1) + 1):
				_houses[z * _bw + x].append(one)


# ---------------------------------------------------------------- sight and rounds

func sees(a: Vector2, b: Vector2) -> bool:
	return _ray(a, b, HIDES)


func shot(a: Vector2, b: Vector2) -> bool:
	return _ray(a, b, STOPS)


func _ray(a: Vector2, b: Vector2, what: int) -> bool:
	if far:
		return far.ray(a, b, what)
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
	if self.far:
		return self.far.look_around(at, angle, wide, far, rays)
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
		var was := _full[c] > 0
		_full[c] += by
		var is_now := _full[c] > 0
		if _grid and was != is_now:
			var x := c % _w
			var z := c / _w
			_grid.set_point_solid(Vector2i(x, z), is_now)
			if _hops:
				_hops.changed(c)
			var k := z / WIDE * _ww + x / WIDE
			_taken[k] += 1 if is_now else -1
			_wide.set_point_solid(Vector2i(x / WIDE, z / WIDE), _taken[k] > 0)


## A square is free only if all of its cells are, so a way over free squares can be walked as it is.
func _make_wide() -> void:
	_ww = ceili(float(_w) / WIDE)
	var high := ceili(float(_h) / WIDE)
	_taken.resize(_ww * high)
	_taken.fill(0)
	for i in _full.size():
		if _full[i]:
			_taken[i / _w / WIDE * _ww + i % _w / WIDE] += 1
	_wide = AStarGrid2D.new()
	_wide.region = Rect2i(0, 0, _ww, high)
	_wide.cell_size = Vector2(CELL, CELL) * WIDE
	_wide.offset = Vector2(_x0, _z0) + Vector2(CELL, CELL) * WIDE / 2.0
	_wide.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_wide.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_wide.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_wide.update()
	for i in _taken.size():
		# the last column and row may stick out of the land
		if _taken[i] or (i % _ww + 1) * WIDE > _w or (i / _ww + 1) * WIDE > _h:
			_wide.set_point_solid(Vector2i(i % _ww, i / _ww), true)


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
