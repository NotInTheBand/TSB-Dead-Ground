extends RefCounted
## Cars. They follow lanes, keep their distance, stop for people and at crossings, park, jam, crash and get left behind.
## A car moves in the body: `drive` gives it points, `pace` a speed. Here is only decided how fast it may be, so the
## body may as well be a game that drives a real vehicle and tells where it is.
## Whoever sits at the wheel is a person of rules/people.gd with a mood, or a player.

class Car:
	var id := ""
	var kind := ""
	var look := {}
	var at := Vector2.ZERO
	var facing := 0.0
	var nose := Vector2.RIGHT          # where it points
	var speed := 0.0
	var last := Vector2.ZERO           # where one that nobody steers was a moment ago
	var half := 2.0                    # half its length
	var wide := 0.85                   # half its width
	var top := 13.0
	var mode := "parked"               # parked starting drive left
	var health := 100.0
	var state := "whole"               # whole damaged burnt
	var driver := ""
	var hero := false                  # a player drives
	var riders: Array = []             # who else sits in it: ids
	var seats := 4
	var owner := ""                    # walks back to it and drives off
	var players := false               # players may take it
	var fuel := true
	var needs := ""                    # a thing it lacks, by its id in things.json
	var cold := 0.0                    # seconds it takes to start, if not as long as others of its kind
	var turns := 0.0                   # when the starter is heard again
	var engine := false
	var dark := false			# the headlights are switched off, by a player
	var doors := false
	var horn := 0.0                    # sounds until then
	var alarm := false                 # has one
	var alarm_until := 0.0
	var ready_at := 0.0
	# The way
	var path := PackedVector2Array()
	var far := PackedFloat32Array()
	var lim := PackedFloat32Array()
	var on := PackedInt32Array()       # which lane each point belongs to
	var marks: Array = []
	var seg := 0
	var s := 0.0
	var goal := ""
	var park := ""                     # the parking place it goes to
	var line := ""                     # bus line
	var holds := ""                    # the crossing it may use
	# The moment
	var allowed := 0.0
	var wait := 0.0
	var why := ""
	var by := ""
	var asked := 0.0
	var rash := false                  # doesn't ask at crossings
	var was_mood := 0
	var blind := 0.0                   # sees nothing until then
	var pull := 0.0
	var slow_until := 0.0
	var next_noise := 0.0
	var next_honk := 0.0
	var next_try := 0.0
	var tries := 0
	var crashed := 0.0
	var stop_until := 0.0
	var brakes := false                # a player wants to stop
	var then := Vector2.INF            # where a player wanted to go before the car had to back out
	var born := 0.0
	var flashes := 0.0                 # to warn others: -1 once it meets a player, then the time until which it does

const EVERY := 3                       # each car thinks in every third tick
const NEARBY := 120.0                  # metres. An order to a place so near means the street it lies in
const FAR := 180.0                     # metres. So far from every player a car thinks half as often

var soft := 1.0             # how much an infected that is run into harms a car (lv "car")
var cars := {}                         # id -> Car
var all: Array[Car] = []
var roads                              # rules/roads
var short_way := {}                    # cars of players that go through side streets, because the main roads lead far around
var broken := false                    # everybody leaves
var shut := false                      # nobody drives in by themselves any more
var trips := []                         # who is on a long drive over a large land (rules/trips.gd)
var trips_at := 0.0
var stranded := []                      # their cars that never arrived
var gone := {"left": 0, "fled": 0, "crashes": 0, "abandoned": 0, "struck": 0}

var _parts := {}
var _body
var _people
var _d := {}
var _things: Dictionary
var _net := {}
var _dice := RandomNumberGenerator.new()
var _time := 0.0
var _n := 0
var _made := 0
var _held := {}                        # crossing -> {car: turn}
var _asks := {}                        # crossing -> {car: [since, turn, how far to the line]}
var _solid: Array[Rect2] = []
var _road: Array[Rect2] = []
var _parking := {}                     # id -> car or ""
var _next_in := 0.0
var _next_out := 0.0
var _more := 0                         # how many still come through after the town broke
var _lines: Array = []
var _struck := {}
var _infected := {}
var _paces := false
var _halts := false
var _far_ones = null                    # rules/trips.gd, if the scene has some


func setup(lib, parts: Dictionary, scene: Dictionary, seed_: int) -> void:
	_parts = parts
	_body = parts.body
	_people = parts.get("people")
	_paces = _body.has_method("pace")
	_halts = _body.has_method("halt")
	_dice.seed = seed_ * 31 + 7
	_d = lib.json("data/traffic")
	_things = lib.json("data/things")
	_net = scene.get("roads", {})
	roads = lib.of("rules/roads").new()
	roads.setup(_net)
	land(scene)
	for p in _net.get("parking", []):
		_parking[p.id] = ""
	for l in _net.get("lines", []):
		_lines.append({"what": l, "next": float(l.get("first", 5.0)), "car": ""})
	for c in scene.get("cars", []):
		_from_scene(c)
	parts["traffic"] = self
	for i in int(_net.get("moving", 0)):
		_put_on_road(true)
	_next_in = _between(_net.get("every", [3, 7]))
	if _net.has("trips"):
		_far_ones = lib.of("rules/trips").new()
		_far_ones.setup(self, _net)


## What stands in the way of cars and where the road lies. Told anew when a place of a land wakes or falls asleep, then with `parts`:
## what `in_the_way` gave for each piece of it, because going through a whole city again took 10 ms.
func land(scene: Dictionary, parts := []) -> void:
	_solid.clear()
	_road.clear()
	for p in (parts if not parts.is_empty() else [in_the_way(scene)]):
		_solid.append_array(p[0])
		_road.append_array(p[1])


static func in_the_way(scene: Dictionary) -> Array:
	var solid: Array[Rect2] = []
	var road: Array[Rect2] = []
	for b in scene.get("buildings", []):
		solid.append(Rect2(b.rect[0], b.rect[1], b.rect[2], b.rect[3]))
	for p in scene.get("props", []):
		if p.get("blocks", "none") != "none":
			var size: Array = p.get("size", [1, 1])
			var turned := absf(sin(float(p.get("turn", 0.0)))) > 0.7
			var w := Vector2(size[1], size[0]) if turned else Vector2(size[0], size[1])
			solid.append(Rect2((p.at if p.at is Vector2 else Vector2(p.at[0], p.at[1])) - w * 0.5, w))
	for g in scene.get("ground", []):
		if g.get("kind", "") == "road":
			road.append(Rect2(g.rect[0], g.rect[1], g.rect[2], g.rect[3]))
	return [solid, road]


func _rect(r: Array) -> Rect2:
	return Rect2(r[0], r[1], r[2], r[3])


func _v(a) -> Vector2:
	return a if a is Vector2 else Vector2(a[0], a[1])


func _between(a: Array) -> float:
	return _dice.randf_range(a[0], a[1])


# --- Making cars -----------------------------------------------------------------------------------------------------

func _make(id: String, kind: String, at: Vector2, facing: float, look := {}) -> Car:
	var k: Dictionary = _d.kinds.get(kind, _d.kinds.small_car)
	var c := Car.new()
	c.id = id
	c.kind = kind
	c.at = at
	c.facing = facing
	c.nose = Vector2.from_angle(facing)
	c.half = k.long * 0.5
	c.wide = k.wide * 0.5
	c.top = k.speed
	c.seats = int(k.seats)
	c.look = {"model": kind, "paint": k.paints[_dice.randi() % k.paints.size()]}
	c.look.merge(look, true)
	c.look["long"] = k.long
	c.look["wide"] = k.wide
	c.alarm = _dice.randf() < k.get("alarm", 0.0)
	c.born = _time
	cars[id] = c
	all.append(c)
	_body.put(id, "car", at, facing, c.look)
	return c


func _from_scene(e: Dictionary) -> void:
	var c := _make(e.id, e.get("kind", "small_car"), _v(e.at), float(e.get("facing", 0.0)), e.get("look", {}))
	c.health = {"whole": 100.0, "damaged": 45.0, "burnt": 0.0}.get(e.get("state", "whole"), 100.0)
	c.state = e.get("state", "whole")
	c.players = e.get("players", false)
	c.fuel = e.get("fuel", true)
	c.needs = e.get("needs", "")
	c.cold = float(e.get("cold", 0.0))
	c.alarm = e.get("alarm", c.alarm) and c.state != "burnt"
	c.owner = e.get("owner", "")
	c.doors = e.get("doors", false)
	c.engine = e.get("engine", false)
	for p in _net.get("parking", []):
		if _v(p.at).distance_to(c.at) < 2.0:
			_parking[p.id] = c.id
			c.park = p.id
	if e.has("goal"):
		c.driver = _people.in_car(c.id, c.at, e.get("driver", "")) if _people else "nobody"
		c.engine = true
		c.mode = "drive"
		_to(c, e.goal)


## Puts one more car on the road: at the beginning anywhere, later where roads come into the scene.
func _put_on_road(anywhere := false, kind := "", from := "", goal := "") -> Car:
	var lane := -1
	var s := 0.0
	if kind == "":
		kind = _pick_kind()
	var half: float = _d.kinds[kind].long * 0.5
	if anywhere:
		for i in 30:
			var p = roads.pieces[_dice.randi() % roads.pieces.size()]
			if p.turn or p.length < 16.0:
				continue
			var at_s := _dice.randf_range(half + 1.0, p.length - half - 6.0)
			if _is_free(roads.on(p.points, p.far, at_s), half * 2.0 + 5.0):
				lane = p.id
				s = at_s
				break
	else:
		var ins: Array = _net.get("in", [])
		if from == "":
			from = ins[_dice.randi() % ins.size()]
		lane = roads.starts[from][0]
		if not _is_free(roads.pieces[lane].points[0], half * 2.0 + 7.0):
			lane = -1
	if lane < 0:
		return null
	var p = roads.pieces[lane]
	var here: Vector2 = roads.on(p.points, p.far, s)
	var ahead: Vector2 = roads.on(p.points, p.far, s + 1.0)
	_made += 1
	var c := _make("car_%d" % _made, kind, here, (ahead - here).angle())
	c.driver = _people.in_car(c.id, c.at) if _people else "nobody"
	c.engine = true
	if goal == "":
		var outs: Array = _net.get("out", []).duplicate()
		outs.erase(p.from)
		goal = _net.get("flee", "") if broken else outs[_dice.randi() % outs.size()]
		if not broken and _dice.randf() < _d.park_chance and _d.kinds[kind].get("parks", false):
			for id in _parking:
				if _parking[id] == "" and _dice.randf() < 0.5:
					_parking[id] = c.id
					c.park = id
					break
	c.mode = "drive"
	if not _to(c, goal, lane, s):
		_away(c)
		return null
	return c


func _pick_kind() -> String:
	var roll := _dice.randf()
	for k in _d.mix:
		roll -= _d.mix[k]
		if roll <= 0.0:
			return k
	return "small_car"


func _is_free(at: Vector2, room: float) -> bool:
	for o in all:
		if o.at.distance_to(at) < room + o.half:
			return false
	return true


# --- Ways ------------------------------------------------------------------------------------------------------------

## Sends a car to the end of the road called `goal`, or to the parking place it has. False if no way leads there.
## `given`: the lanes to take, if somebody knows them already.
func _to(c: Car, goal: String, lane := -1, s := 0.0, given := []) -> bool:
	c.goal = goal
	var line := PackedVector2Array()
	var on := PackedInt32Array()
	var lim := PackedFloat32Array()
	var marks: Array = []
	if lane < 0:
		if c.mode == "drive" and c.on.size() > c.seg + 1 and c.on[c.seg + 1] >= 0 and c.path.size() > 1:
			lane = c.on[c.seg + 1]
			s = _place_on(lane, c.at)
		else:
			# From beside the road: a bow onto the lane, some metres on.
			var got: Dictionary = roads.nearest(c.at, c.nose)
			if got.piece < 0:
				return false
			lane = got.piece
			var p = roads.pieces[lane]
			s = got.s + clampf(got.off * 2.6, 7.0, 14.0)
			if s > p.length - 0.5:
				if p.length - got.s < 5.5:
					return false            # no room before the crossing
				s = p.length - 0.5
			var into: Vector2 = roads.on(p.points, p.far, s)
			var way: Vector2 = (into - roads.on(p.points, p.far, s - 1.0)).normalized()
			line = _bow(c.at, c.nose, into, way)
			line.remove_at(line.size() - 1)
			for i in line.size():
				on.append(-1)
				lim.append(4.0)
			marks.append({"i": 1, "kind": "merge", "piece": lane, "s": s})
	var stop_at := -1.0
	var last_lane := -1
	var spot := {}
	if c.park != "" and c.mode != "parked" and c.mode != "starting":
		for p in _net.get("parking", []):
			if p.id == c.park:
				spot = p
		if not spot.is_empty():
			var got: Dictionary = roads.nearest(_v(spot.at), Vector2.from_angle(spot.facing))
			last_lane = got.piece
			stop_at = got.s - 9.5
			if stop_at < 1.0:
				last_lane = -1
	var lanes: Array = given if not given.is_empty() else roads.route(lane, goal, last_lane, _dice.randf)
	if lanes.is_empty() and last_lane >= 0:
		stop_at = -1.0
		lanes = roads.route(lane, goal, -1, _dice.randf)
	if stop_at < 0.0 and c.park != "" and c.mode != "parked" and c.mode != "starting":
		_parking[c.park] = ""
		c.park = ""
	if lanes.is_empty():
		return false
	for k in lanes.size():
		var p = roads.pieces[lanes[k]]
		var crossing: bool = p.turn and roads.ways_at[p.from] > 2
		if crossing and k > 0:
			marks.append({"i": line.size() - 1, "kind": "line", "piece": p.id, "at": p.from})
		for i in p.points.size():
			if k == 0 and p.far[i] <= s + 0.3:
				if i + 1 < p.points.size() and p.far[i + 1] > s + 0.3:
					line.append(roads.on(p.points, p.far, s))
					on.append(p.id)
					lim.append(p.speed)
				continue
			if k == lanes.size() - 1 and stop_at >= 0.0 and p.far[i] > stop_at:
				line.append(roads.on(p.points, p.far, stop_at))
				on.append(p.id)
				lim.append(4.0)
				break
			if k > 0 and i == 0:
				continue
			line.append(p.points[i])
			on.append(p.id)
			lim.append(p.speed)
		if crossing:
			marks.append({"i": line.size() - 1, "kind": "clear", "at": p.from})
	if stop_at >= 0.0 and not spot.is_empty():
		var to := _v(spot.at)
		var along := Vector2.from_angle(spot.facing)
		var bow := _bow(line[-1], (line[-1] - line[-2]).normalized(), to - along * 3.0, along)
		bow.append(to)                      # the last bit straight, or it stands askew
		for i in range(1, bow.size()):
			line.append(bow[i])
			on.append(-1)
			lim.append(3.0)
	else:
		if _net.has("gate") and _net.gate.point == goal:
			marks.append({"i": maxi(1, line.size() - 3), "kind": "gate"})
		if c.line != "" and not broken:
			_mark_stops(c, line, marks)
	if line.size() < 2:
		return false
	c.path = line
	c.on = on
	c.lim = lim
	marks.sort_custom(func(a, b): return a.i < b.i)
	c.marks = marks
	_begin(c)
	return true


func _place_on(lane: int, at: Vector2) -> float:
	var p = roads.pieces[lane]
	var best := INF
	var s := 0.0
	for i in p.points.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(at, p.points[i], p.points[i + 1])
		if q.distance_to(at) < best:
			best = q.distance_to(at)
			s = p.far[i] + q.distance_to(p.points[i])
	return s


func _mark_stops(c: Car, line: PackedVector2Array, marks: Array) -> void:
	for l in _lines:
		if l.what.id != c.line:
			continue
		for stop in _net.get("stops", []):
			if not l.what.stops.has(stop.id):
				continue
			var best := 3.5
			var at := -1
			for i in line.size():
				if line[i].distance_to(_v(stop.at)) < best:
					best = line[i].distance_to(_v(stop.at))
					at = i
			if at > 0:
				marks.append({"i": at, "kind": "stop", "stop": stop.id})


func _bow(a: Vector2, da: Vector2, b: Vector2, db: Vector2) -> PackedVector2Array:
	var d := a.distance_to(b) * 0.45
	var out := PackedVector2Array()
	var n := maxi(5, ceili(a.distance_to(b) / 1.5))
	for i in n + 1:
		out.append(a.bezier_interpolate(a + da * d, b - db * d, b, float(i) / n))
	return out


## The path is set: tell the body.
func _begin(c: Car) -> void:
	c.far = roads.lengths(c.path)
	c.brakes = false
	c.seg = 0
	c.s = 0.0
	c.mode = "drive"
	c.wait = 0.0
	c.why = ""
	c.allowed = minf(maxf(c.speed, 1.0), c.top)
	_body.drive(c.id, Array(c.path), c.allowed)


## After the points were moved: from here on the body gets the rest of them anew.
func _anew(c: Car) -> void:
	c.far = roads.lengths(c.path)
	var rest := [c.at]
	for i in range(c.seg + 1, c.path.size()):
		if i > c.seg + 1 or c.path[i].distance_to(c.at) > 1.0:
			rest.append(c.path[i])
	if rest.size() > 1:
		_body.drive(c.id, rest, maxf(c.allowed, 1.0))


# --- Every tick ------------------------------------------------------------------------------------------------------

func tick(dt: float) -> void:
	_time += dt
	_n += 1
	if _n % 4 == 1 and _parts.has("infected"):
		_infected = _parts.infected.call()
	_flow()
	if _far_ones != null and _n % 20 == 11:
		_far_ones.tick()
	for i in range(all.size() - 1, -1, -1):
		var c := all[i]
		if (i + _n) % EVERY == 0:
			_look_after(c, dt * EVERY)
		if c.mode == "back":
			_roll_back(c, dt)
			continue
		if c.mode == "wild":
			c.at = _body.where(c.id)
			c.facing = _body.facing(c.id)
			c.nose = Vector2.from_angle(c.facing)
			c.speed = c.at.distance_to(c.last) / dt
			c.last = c.at
			continue
		if c.mode != "drive":
			continue
		var was := c.at
		c.at = _body.where(c.id)
		c.facing = _body.facing(c.id)
		c.nose = Vector2.from_angle(c.facing)
		var moved := (c.at - was).dot(c.nose) / dt
		c.speed = lerpf(c.speed, moved, 0.6) if absf(moved) > 0.01 else 0.0
		if not _slide_by(c, dt):
			continue
		var n := c.path.size()
		# a player's car that turned round cuts the last corner of it. It would crawl along the whole road at that corner's speed
		while c.seg < n - 2 and ((c.at - c.path[c.seg + 1]).dot(c.path[c.seg + 2] - c.path[c.seg]) > 0.0
				or c.hero and c.at.distance_to(c.path[c.seg + 1]) > 1.5 and range(2, mini(5, n - c.seg)).any(func(k): return c.at.distance_to(c.path[c.seg + k]) < c.at.distance_to(c.path[c.seg + 1]))):
			c.seg += 1
		if c.seg < n - 1:
			var a := c.path[c.seg]
			var ab := c.path[c.seg + 1] - a
			var l := ab.length_squared()
			c.s = c.far[c.seg] + (clampf((c.at - a).dot(ab) / l, 0.0, 1.0) * sqrt(l) if l > 0.0 else 0.0)
		if (i + _n) % EVERY == 0 and ((i + _n) % (EVERY * 2) == 0 or c.hero or not _is_far(c.at)):
			_mind(c, dt * EVERY * (2 if _is_far(c.at) else 1))


func _is_far(at: Vector2) -> bool:
	if not _parts.has("heroes"):
		return false
	var players: Array = _parts.heroes.call()
	return not players.is_empty() and players.all(func(h): return h.at.distance_squared_to(at) > FAR * FAR)


## A player backs up a few metres: stops before cars and people.
func _roll_back(c: Car, dt: float) -> void:
	var was := c.at
	c.at = _body.where(c.id)
	c.facing = _body.facing(c.id)
	c.nose = Vector2.from_angle(c.facing)
	c.speed = (c.at - was).dot(c.nose) / dt
	var next := c.at - c.nose * 0.5
	var stop: bool = not _body.is_going(c.id) or c.brakes
	for o in all:
		if o != c and o.at.distance_to(next) < c.half + o.half + 0.5 and _deep(next, c, o) > maxf(0.0, _deep(c.at, c, o)):
			stop = true
	if _people:
		for p in _people.all:
			var r: Vector2 = p.at - c.at
			if p.state == "up" and r.length_squared() < 40.0 and absf(c.nose.cross(r)) < c.wide + 0.3 and r.dot(c.nose) < 0.0 and -r.dot(c.nose) < c.half + 1.0:
				stop = true
	if stop:
		var then := c.then if not c.brakes else Vector2.INF
		c.then = Vector2.INF
		_body.stop(c.id)
		c.brakes = false
		c.speed = 0.0
		c.mode = "ready"
		c.path = PackedVector2Array()
		if then != Vector2.INF and not _nose_stuck(c):
			drive_to(c.driver, then)


## Whether another car stands right before the nose, so that no curve leads away.
func _nose_stuck(c: Car) -> bool:
	return all.any(func(o): return o != c and o.at.distance_to(c.at) < c.half + o.half + 3.0 and _deep(c.at + c.nose * 1.4, c, o) > maxf(0.0, _deep(c.at, c, o)))


## Straight back, as far as there is room and no further than `most` metres.
func _straight_back(c: Car, most: float) -> PackedVector2Array:
	var line := PackedVector2Array([c.at])
	for i in range(1, int(most) + 1):
		var p := c.at - c.nose * float(i)
		var tail := p - c.nose * c.half
		if _solid.any(func(r): return r.grow(c.wide).has_point(tail)) or all.any(func(o): return o != c and _deep(p, c, o) > maxf(0.0, _deep(c.at, c, o))):
			break
		line.append(p)
	return line


## Boxes never go into each other, whatever the drivers think. False if this car was stopped for it.
func _slide_by(c: Car, dt: float) -> bool:
	if c.speed < 0.3:
		return true
	var next := c.at + c.nose * (c.speed * dt * 1.6 + 0.04)
	for o in all:
		if o == c:
			continue
		var r := o.at - next
		var room := c.half + o.half + 0.6
		if r.length_squared() > room * room:
			continue
		var deep := _deep(next, c, o)
		if deep > 0.02 and deep > _deep(c.at, c, o) + 0.002:
			var closing := c.speed - o.speed * o.nose.dot(c.nose)
			if closing > _d.crash_speed:
				_crash(c, o, closing)
			else:
				_stand(c)
				c.why = "car"
				c.by = o.id
			return false
	return true


## How deep the box of `c`, if it were at `at`, lies in that of `o`. Below zero: not at all.
func _deep(at: Vector2, c: Car, o: Car) -> float:
	var r := o.at - at
	var a := absf(c.nose.dot(o.nose))
	var b := absf(c.nose.cross(o.nose))
	var least := c.half + o.half * a + o.wide * b - absf(r.dot(c.nose))
	least = minf(least, c.wide + o.half * b + o.wide * a - absf(c.nose.cross(r)))
	least = minf(least, o.half + c.half * a + c.wide * b - absf(r.dot(o.nose)))
	return minf(least, o.wide + c.half * b + c.wide * a - absf(o.nose.cross(r)))


## New cars, bus lines, and whether everybody leaves.
func _flow() -> void:
	if _n % 20 != 0:
		return
	if not broken and _people and _people.share_afraid() >= _d.break_at:
		flee()
	if broken:
		# Others come through from further off, on the same way out.
		if _more > 0 and _time >= _next_in:
			_next_in = _time + _between(_net.get("every", [3, 7]))
			var from: Array = _net.get("in", []).filter(func(n): return n != _net.flee)
			if not from.is_empty() and moving() < int(_net.get("moving", 0)) + 6 and _put_on_road(false, "", from[_dice.randi() % from.size()]):
				_more -= 1
		return
	for l in _lines:
		if l.car == "" and _time >= l.next:
			var c := _put_on_road(false, l.what.get("car", "bus"), l.what.in, l.what.out)
			if c:
				l.car = c.id
				c.line = l.what.id
				c.look["line"] = l.what.id
				if _people and l.what.has("driver"):
					_people.gets_name(c.driver, l.what.driver)
				for i in int(l.what.get("riders", 4)):
					c.riders.append(_people.in_car(c.id, c.at) if _people else "")
				_mark_stops(c, c.path, c.marks)
				c.marks.sort_custom(func(a, b): return a.i < b.i)
		elif l.car != "" and not cars.has(l.car):
			l.car = ""
			l.next = _time + float(l.what.get("every", 60.0))
	if shut:
		return
	if _time >= _next_in and not _net.get("in", []).is_empty():
		_next_in = _time + _between(_net.get("every", [3, 7]))
		if moving() < int(_net.get("moving", 0)):
			_put_on_road()


func moving() -> int:
	var n := 0
	for c in all:
		if c.mode == "drive" and not c.hero:
			n += 1
	return n


## The town breaks: every driver takes the same road out.
func flee() -> void:
	if broken or not roads.spots.has(_net.get("flee", "")):
		return
	broken = true
	_more = int(_net.get("follow", 0))
	for c in all.duplicate():
		if c.mode == "drive" and not c.hero:
			_turn_to_flee(c)


func _turn_to_flee(c: Car) -> void:
	if c.park != "":
		_parking[c.park] = ""
		c.park = ""
	if c.goal == _net.flee:
		return
	# Whoever is nearly out of the town goes on. The others may turn in the road.
	var lane = roads.pieces[c.on[mini(c.seg + 1, c.on.size() - 1)]] if c.on[mini(c.seg + 1, c.on.size() - 1)] >= 0 else null
	if lane and not lane.turn and roads.ways_at[lane.to] < 2:
		if lane.length - _place_on(lane.id, c.at) > 25.0 and _round(c, lane):
			return
		return
	_to(c, _net.flee)


## Turns in the road, for which there has to be room.
func _round(c: Car, lane) -> bool:
	if c.half > 2.7 or lane.back < 0:
		return false
	var back = roads.pieces[lane.back]
	var s: float = _place_on(back.id, c.at) - 3.0
	if s < 1.0 or s > back.length - 10.0:
		return false
	for o in all:
		if o != c and o.at.distance_to(c.at + c.nose * 4.0) < 9.0 + o.half and (o.at - c.at).dot(c.nose) > -2.0:
			return false
	var left := Vector2(c.nose.y, -c.nose.x)
	var start := c.at + c.nose * 2.0 - left * 0.9
	var line := PackedVector2Array([c.at, start])
	var r := (lane.wide * 0.5 + 0.9) as float
	var mid := start + left * r
	for i in range(1, 7):
		line.append(mid - left.rotated(-PI * i / 6.0) * r)
	if not _is_open(line, c.wide):
		return false
	var got: bool = _to(c, _net.flee, back.id, s)
	if not got:
		return false
	var cut := 0
	while cut < c.path.size() - 2 and c.path[cut].distance_to(line[-1]) > 2.5:
		cut += 1
	cut += 2
	var n := line.size()
	var path := line.duplicate()
	var on := PackedInt32Array()
	var lim := PackedFloat32Array()
	for i in n:
		on.append(-1)
		lim.append(3.5)
	for i in range(cut, c.path.size()):
		path.append(c.path[i])
		on.append(c.on[i])
		lim.append(c.lim[i])
	for m in c.marks:
		m.i = maxi(m.i + n - cut, n)
	c.path = path
	c.on = on
	c.lim = lim
	_begin(c)
	return true


## Nothing built in the way.
func _is_open(line: PackedVector2Array, wide: float) -> bool:
	for p in line:
		for r in _solid:
			if r.grow(wide + 0.1).has_point(p):
				return false
	return true


# --- At the wheel ----------------------------------------------------------------------------------------------------

func _mind(c: Car, dt: float) -> void:
	var mood: int = 1 if c.hero else (_people.mood_of(c.driver) if _people else 0)
	var m: Dictionary = _d.moods[mood]
	if mood == 3 and c.was_mood < 3:
		c.rash = _dice.randf() < _d.rash
	c.was_mood = mood
	var v := maxf(c.speed, 0.0)
	var hard: float = m.brake
	var look := clampf(v * 1.6 + v * v / (2.0 * hard) + 6.0, 9.0, 40.0)
	var want: float = c.top
	var why := ""
	var by := ""
	var n := c.path.size()
	var fast: float = m.speed
	var worn := 0.7 if c.state == "damaged" else 1.0

	# How fast the way ahead allows
	var i := c.seg + 1
	want = minf(want, c.lim[mini(i, n - 1)] * fast)
	while i < n and c.far[i] - c.s < look:
		var l := c.lim[i] * fast
		if l < want:
			want = minf(want, sqrt(l * l + 2.0 * hard * 0.6 * (c.far[i] - c.s)))
		i += 1
	if c.far[-1] - c.s < 0.3 or not _body.is_going(c.id) and c.far[-1] - c.s < 2.5 or c.hero and v < 0.1 and c.far[-1] - c.s < 1.0:
		_arrived(c)
		return

	# Lines, stops, the way out
	var front := c.s + c.half
	while not c.marks.is_empty():
		var k: Dictionary = c.marks[0]
		var d := c.far[k.i] - front
		if k.kind == "clear":
			if c.s - c.half > c.far[k.i] - 1.0:
				_release(c)
				c.marks.pop_front()
				continue
			break
		if d > look:
			break
		var hold := false
		if k.kind == "line":
			hold = not _may_cross(c, k, d, mood)
			if not hold:
				c.holds = k.at
				if not _held.has(k.at):
					_held[k.at] = {}
				_held[k.at][c.id] = k.piece
				if _asks.has(k.at):
					_asks[k.at].erase(c.id)
		elif k.kind == "merge":
			hold = mood < 3 and c.wait < 25.0 and not _may_merge(c, k)
			d = 0.0
		elif k.kind == "gate":
			hold = _time < _next_out
			if d < 1.5 and not hold:
				_next_out = _time + _between(_net.gate.every)
			elif not hold:
				hold = true                 # only whoever stands there takes a turn
		elif k.kind == "stop":
			d = c.far[k.i] - c.s
			hold = _at_stop(c, k, d)
		if hold:
			var to := sqrt(2.0 * hard * 0.6 * maxf(d - 0.4, 0.0)) if k.kind != "stop" else sqrt(2.0 * 2.0 * maxf(d - 0.1, 0.0))
			if to < want:
				want = to
				why = k.kind
			break
		if k.kind == "gate" and d >= 1.5:
			break
		c.marks.pop_front()

	# What stands or drives in the way
	if _time >= c.blind:
		if mood == 3 and _dice.randf() < _d.blind_chance * dt:
			c.blind = _time + _between(_d.blind)
	var got := _ahead(c, look, mood)
	if not got.is_empty():
		var gap: float = got.gap
		var theirs: float = got.speed
		var touch := (v - theirs) * dt + 0.15
		if got.kind == "car" and gap < touch and v - theirs > _d.crash_speed:
			_crash(c, cars[got.id], v - theirs)
			return
		if _time >= c.blind or got.kind == "car" and gap < 2.0:
			var keep: float = m.gap if got.kind == "car" else 1.6
			if got.kind == "car" and _is_dead(cars[got.id]):
				keep = 4.0
			var room := maxf(gap - keep, 0.0)
			var to := minf(sqrt(theirs * theirs + 2.0 * hard * 0.6 * room), theirs + room / m.time)
			if gap < 0.7:
				to = 0.0
			if to < want:
				want = to
				why = got.kind
				by = got.id
				if got.kind == "car" and _is_dead(cars[got.id]) and gap > 2.5 and _time >= c.next_try:
					c.next_try = _time + 1.0
					if _around(c, cars[got.id], gap):
						return
	want *= worn
	if c.brakes:
		want = 0.0
		if v < 0.2:
			c.brakes = false
			_arrived(c)
			_body.stop(c.id)
			return
	if _time < c.slow_until:
		want = minf(want, c.speed * 0.72)
	var pushed := _bodies_in_front(c, v, mood)
	if pushed >= 3:
		want = 0.0
		why = "bodies"
	elif pushed > 0 and mood >= 2:
		want *= 1.0 - 0.3 * pushed

	if want < 0.12:
		want = 0.0
	c.why = why
	c.by = by
	# Told again now and then if it doesn't do what it was told: another body has a will of its own
	if absf(want - c.allowed) > 0.05 or want < 0.05 and c.speed > 0.1 or want > 0.5 and v < 0.1 and _n % 20 < EVERY:
		c.allowed = want
		if _paces:
			_body.pace(c.id, want, hard)
		elif want == 0.0:
			_body.stop(c.id)
		else:
			_anew(c)
	if v < 0.4 and want < 0.6:
		c.wait += dt
		if why in ["car", "person", "bodies", "line"]:
			_impatient(c, mood, m)
	else:
		c.wait = maxf(0.0, c.wait - dt * 2.0)
		if v > 2.0:
			c.tries = 0


## Nobody will move this car.
func _is_dead(o: Car) -> bool:
	return o.mode == "left" or o.mode == "parked"


## The nearest thing on the way: {"kind", "id", "gap", "speed"}
func _ahead(c: Car, look: float, mood: int) -> Dictionary:
	var reach := look + c.half
	var out := {}
	var best := look
	# On a straight way a look along the nose is enough.
	var straight := true
	var i := c.seg + 1
	var n := c.path.size()
	while i < n and straight:
		var d := c.path[i] - c.at
		if absf(d.cross(c.nose)) > 0.35:
			straight = false
		if c.far[i] - c.s > reach:
			break
		i += 1
	var brakes := mood < 3 or c.hero
	for o in all:
		if o == c:
			continue
		var r := o.at - c.at
		var room := reach + o.half
		if r.length_squared() > room * room:
			continue
		var steps := 1 if o.half < 3.0 else 2
		var part := (o.half - o.wide) / steps
		for k in range(-steps, steps + 1):
			var q := o.at + o.nose * (part * k)
			var f := _along(c, q, reach + 1.0, straight)
			if f.x < c.half * 0.5 or absf(f.y) > c.wide + o.wide + 0.22:
				continue
			var gap := f.x - o.wide - c.half
			if k == 0 and gap < -1.5:
				continue
			if gap < best:
				best = gap
				# somebody at the wheel who meets another one has only his share of the room between them
				if c.hero and o.speed > 1.0 and o.nose.dot(c.nose) < -0.3:
					gap *= maxf(c.speed, 1.0) / (maxf(c.speed, 1.0) + o.speed)
				out = {"kind": "car", "id": o.id, "gap": maxf(gap, 0.0), "speed": maxf(0.0, o.speed * o.nose.dot(c.nose))}
	if brakes and _people:
		for p in _people.all:
			if p.state == "car" or p.state == "inside":
				continue
			var r: Vector2 = p.at - c.at
			if r.length_squared() > reach * reach:
				continue
			var f := _along(c, p.at, reach, straight)
			if f.x < c.half - 0.2:
				continue
			var side := absf(f.y)
			var gap := f.x - c.half - 0.3
			if side > c.wide + 0.5:
				if p.speed < 0.3 or side > c.wide + 4.0:
					continue
				# Walks towards the way: there before the car is past?
				var g := _along(c, p.at + p.way * 0.5, reach, straight)
				var nearer: float = (side - absf(g.y)) * 2.0 * p.speed
				if nearer < 0.15 or (side - c.wide - 0.4) / nearer > gap / maxf(c.speed, 1.5) + 1.2:
					continue
			if gap < best:
				best = gap
				out = {"kind": "person", "id": p.id, "gap": maxf(gap, 0.0), "speed": 0.0}
	if _parts.has("heroes"):
		for h in _parts.heroes.call():
			if h.get("car", "") != "":
				continue
			var f := _along(c, h.at, reach, straight)
			if f.x > c.half - 0.2 and absf(f.y) < c.wide + 0.6 and f.x - c.half - 0.3 < best and brakes:
				best = f.x - c.half - 0.3
				out = {"kind": "person", "id": h.id, "gap": maxf(best, 0.0), "speed": 0.0}
	if mood < 2 and not c.hero:
		# Who doesn't know yet takes them for people.
		for id in _infected:
			var e: Dictionary = _infected[id]
			if not e.get("up", true) or e.at.distance_squared_to(c.at) > reach * reach:
				continue
			var f := _along(c, e.at, reach, straight)
			if f.x > c.half - 0.2 and absf(f.y) < c.wide + 0.5 and f.x - c.half - 0.3 < best:
				best = f.x - c.half - 0.3
				out = {"kind": "person", "id": id, "gap": maxf(best, 0.0), "speed": 0.0}
	return out


## A place as seen from the way: metres along it from the middle of the car, metres beside it.
func _along(c: Car, q: Vector2, reach: float, straight: bool) -> Vector2:
	if straight:
		var r := q - c.at
		return Vector2(r.dot(c.nose), c.nose.cross(r))
	var best := INF
	var out := Vector2(-1.0, 99.0)
	var i := c.seg
	var n := c.path.size() - 1
	while i < n and c.far[i] - c.s < reach:
		var a := c.path[i]
		var ab := c.path[i + 1] - a
		var l := ab.length_squared()
		if l > 0.0:
			var t := clampf((q - a).dot(ab) / l, 0.0, 1.0)
			var off := q - (a + ab * t)
			var d := off.length_squared()
			if d < best:
				best = d
				out = Vector2(c.far[i] + sqrt(l) * t - c.s, sqrt(d) * signf(ab.cross(off)))
		i += 1
	return out


func _may_cross(c: Car, k: Dictionary, d: float, mood: int) -> bool:
	if mood == 3 and c.rash:
		return true
	if d > maxf(4.0, c.speed * 1.4 + 2.0):
		return false
	var turn = roads.pieces[k.piece]
	if not _asks.has(k.at):
		_asks[k.at] = {}
	var asks: Dictionary = _asks[k.at]
	if not asks.has(c.id):
		asks[c.id] = [_time, k.piece, 0.0]
	var since: float = asks[c.id][0]
	for id in _held.get(k.at, {}):
		if id != c.id and turn.against.has(_held[k.at][id]):
			return false
	for id in asks:
		# First come, first served, or a stream of cars never lets anybody in.
		if id != c.id and asks[id][0] < since - 0.01 and turn.against.has(asks[id][1]) and _time - asks[id][2] > 1.0:
			return false
	# Not into a crossing that it can't leave again.
	var lane = roads.pieces[turn.next[0]]
	var room := c.half * 2.0 + 2.5
	for o in all:
		if o == c or o.mode != "drive" or o.on.is_empty():
			continue
		var on := o.on[mini(o.seg + 1, o.on.size() - 1)]
		if (on == lane.id or roads.pieces[on].next.has(lane.id) if on >= 0 else false) and o.speed < 2.5:
			if on != lane.id or o.at.distance_to(lane.points[0]) - o.half < room:
				if on == lane.id or o.holds == k.at:
					asks[c.id][2] = _time       # the others needn't wait for this one
					return false
	return true


func _release(c: Car) -> void:
	if c.holds != "" and _held.has(c.holds):
		_held[c.holds].erase(c.id)
	for at in _asks:
		_asks[at].erase(c.id)
	c.holds = ""


func _may_merge(c: Car, k: Dictionary) -> bool:
	for o in all:
		if o == c or o.mode != "drive" or o.speed < 0.5 or o.on.is_empty():
			continue
		var on := o.on[mini(o.seg + 1, o.on.size() - 1)]
		if on < 0 or on != k.piece and not roads.pieces[on].next.has(k.piece):
			continue
		var s := _place_on(k.piece, o.at)
		if on != k.piece:
			s = -o.at.distance_to(roads.pieces[k.piece].points[0])
		if s < k.s + 2.0 and s > k.s - 12.0 - o.speed * 2.5:
			return false
	return true


func _at_stop(c: Car, k: Dictionary, d: float) -> bool:
	if broken:
		return false
	if d > 1.0 or c.speed > 0.6:
		return true
	if c.stop_until == 0.0:
		c.stop_until = _time + _between(_d.stop_seconds)
		c.doors = true
		_noise("doors", c.at, 8.0, c.id)
		if _people:
			var out := mini(c.riders.size(), _dice.randi_range(1, 3))
			for i in out:
				_people.out_of_car(c.riders.pop_back(), _door(c, i, 1.0), "off_the_bus")
	if _time > c.stop_until + 12.0 or _time > c.stop_until and not (_people and _people.is_boarding(k.stop)):
		c.stop_until = 0.0
		c.doors = false
		return false
	return true


## The bus that stands at this stop with open doors, or "".
func bus_at(stop: String) -> String:
	for c in all:
		if c.stop_until > 0.0 and not c.marks.is_empty() and c.marks[0].get("stop", "") == stop and c.riders.size() < c.seats - 1:
			return c.id
	return ""


func door(car: String) -> Vector2:
	return _door(cars[car], 0, 1.0) if cars.has(car) else Vector2.INF


## Where somebody gets out: side 1 is the kerb, -1 the driver's side.
func _door(c: Car, n := 0, side := -1.0) -> Vector2:
	var right := Vector2(-c.nose.y, c.nose.x)
	for s in [side, -side]:
		var at: Vector2 = c.at + right * s * (c.wide + 0.55) + c.nose * (c.half * 0.3 - n * 1.1)
		var open := true
		for r in _solid:
			if r.has_point(at):
				open = false
		for o in all:
			if o != c and open:
				var d: Vector2 = at - o.at
				open = absf(d.dot(o.nose)) > o.half + 0.2 or absf(o.nose.cross(d)) > o.wide + 0.2
		if open:
			return at
	return c.at - c.nose * (c.half + 0.6)


# --- When it doesn't go on -------------------------------------------------------------------------------------------

func _impatient(c: Car, mood: int, m: Dictionary) -> void:
	if c.hero:
		return
	if c.wait > m.patience and _time >= c.next_honk and c.why != "line":
		c.next_honk = _time + _between(_d.honk_again)
		c.horn = _time + 0.7
		_noise("horn", c.at, _d.loud.horn, c.id)
		if _people:
			_people.make_way(c.at + c.nose * (c.half + 2.0), c.nose)
			if _dice.randf() < 0.4:
				_people.says(c.driver, "driver")
	if c.wait < m.round or _time < c.next_try:
		return
	c.next_try = _time + _dice.randf_range(1.5, 3.0)
	if c.why == "car" and cars.has(c.by):
		var o: Car = cars[c.by]
		if (_is_dead(o) or o.crashed > 0.0 or _in_ring(c)) and _around(c, o, c.at.distance_to(o.at) - o.half - c.half):
			return
		if not _is_dead(o) and not _in_ring(c) and c.wait < _d.give_up:
			return                  # an ordinary queue
	c.tries += 1
	if mood == 0 and not broken and c.tries < 40:
		return
	if c.tries >= 3 and (mood >= 2 or broken) and c.wait > _d.leave_after and _people:
		_get_out(c)


## Cars that wait for each other in a circle.
func _in_ring(c: Car) -> bool:
	var at := c
	for i in 12:
		if at.why != "car" or not cars.has(at.by):
			return false
		at = cars[at.by]
		if at == c:
			return true
	return false


## Past a car that nobody moves any more, on either side of it.
func _around(c: Car, o: Car, gap: float) -> bool:
	var first := c.s + c.half + maxf(gap, 0.0)
	var last := first + o.half * 2.0
	# Everything that stands right behind it is passed in one go.
	for turn in 4:
		for x in all:
			if x != c and _is_dead(x):
				var f := _along(c, x.at, last - c.s + 14.0, false)
				if absf(f.y) < c.wide + x.wide + 0.3 and c.s + f.x + x.half > last and c.s + f.x - x.half < last + 7.0:
					last = c.s + f.x + x.half
	if last + 5.0 > c.far[-1]:
		return false
	var up := maxf(3.5, minf(first - c.s - c.half + 2.5, 8.0))
	for off: float in [-2.9, 2.6, -3.6, 3.4]:            # left first
		var path := c.path.duplicate()
		var good := true
		for i in range(c.seg + 1, path.size()):
			var s := c.far[i] - c.s
			var share := 0.0
			if c.far[i] < last + c.half + 1.0:
				share = smoothstep(0.0, up, s)
			else:
				share = 1.0 - smoothstep(0.0, 7.0, c.far[i] - last - c.half - 1.0)
			if share <= 0.0 and c.far[i] > last:
				break
			var a := c.path[i - 1]
			var b := c.path[mini(i + 1, path.size() - 1)]
			var d := (b - a).normalized()
			path[i] = c.path[i] + Vector2(-d.y, d.x) * off * share
			if share > 0.3 and not _is_open(PackedVector2Array([path[i]]), c.wide):
				good = false
				break
			for x in all:
				if x == c:
					continue
				var r := path[i] - x.at
				var clear := c.wide + 0.3
				if absf(r.dot(x.nose)) < x.half + clear and absf(x.nose.cross(r)) < x.wide + clear:
					good = false
				elif off < 0.0 and x.mode == "drive" and x.speed > 1.0 and x.nose.dot(d) < -0.5 and r.length() < 22.0 and absf(d.cross(r)) < 2.5:
					good = false            # somebody comes towards us there
			if not good:
				break
		if good:
			c.path = path
			c.wait = 0.0
			_anew(c)
			return true
	return false


func _crash(c: Car, o: Car, speed: float) -> void:
	gone.crashes += 1
	_stand(c)
	var noise: float = _d.loud.crash
	_noise("crash", c.at + c.nose * c.half, noise, c.id)
	for x in [c, o]:
		# a player's car comes out of a bump with a dent. Several in one moment, while both try to get past, are one
		var hurt: float = speed * _d.crash_hurt
		if x.hero:
			hurt = minf(hurt * 0.5, 18.0) if _time - x.crashed > 4.0 else 0.0
		x.crashed = _time
		if hurt > 0.0:
			hit(x.id, hurt)
	c.speed = 0.0
	if o.mode == "drive":
		_stand(o)
	for x in [c, o]:
		if x.mode == "drive" and not x.hero and _people:
			_people.fright(x.driver, 22.0, c.at)
			if _dice.randf() < _d.leave_after_crash:
				_get_out(x)
			else:
				# Stands a moment, then tries to go on.
				x.slow_until = _time + 2.0


func _stand(c: Car) -> void:
	if _halts:
		_body.halt(c.id)
		if c.mode == "drive" and c.path.size() > 1:
			c.speed = 0.0
			_anew(c)
			c.allowed = 0.0
			if _paces:
				_body.pace(c.id, 0.0, 30.0)
	else:
		_body.stop(c.id)


## Everybody out, the car stays as it is.
func _get_out(c: Car, held_by := "") -> void:
	gone.abandoned += 1
	_release(c)
	if c.park != "" and c.mode == "drive":
		_parking[c.park] = ""
		c.park = ""
	if _halts:
		_body.halt(c.id)
	else:
		_body.stop(c.id)
	c.mode = "left"
	c.speed = 0.0
	c.path = PackedVector2Array()
	c.marks = []
	c.doors = true
	c.players = c.health > 0.0 and _d.kinds[c.kind].get("players", false)
	c.engine = _dice.randf() < float(_net.get("stays_running", _d.stays_running))
	if c.alarm and _dice.randf() < 0.5:
		c.alarm_until = _time + _between(_d.alarm_seconds)
	elif c.crashed > 0.0 and _dice.randf() < 0.3:
		c.horn = _time + _between(_d.alarm_seconds)
	if _people:
		if c.driver != "" and not c.hero:
			_people.out_of_car(c.driver, _door(c), "left_car")
			if held_by != "":
				_people.grab(c.driver, held_by)
		for i in c.riders.size():
			# men of a player's own climb out by themselves (crew_world.gd)
			if not _is_hero(c.riders[i]) and (c.riders[i] == "" or _people.by_id.has(c.riders[i])):
				_people.out_of_car(c.riders[i], _door(c, i, 1.0), "left_car")
	c.driver = ""
	c.hero = false
	c.riders = []


func _is_hero(id: String) -> bool:
	return _parts.has("heroes") and _parts.heroes.call().any(func(h): return h.id == id)


func _arrived(c: Car) -> void:
	_release(c)
	if c.hero:
		c.mode = "drive"
		c.path = PackedVector2Array()
		c.marks = []
		c.speed = 0.0
		c.mode = "ready"
		return
	if c.park != "":
		c.mode = "parked"
		c.wait = 0.0
		c.engine = false
		c.speed = 0.0
		c.owner = c.driver
		c.players = _d.kinds[c.kind].get("players", false) and _dice.randf() < 0.5
		_body.stop(c.id)
		if _people:
			_people.out_of_car(c.driver, _door(c, 0, 1.0), "parked")
		c.driver = ""
		return
	if c.goal in _net.get("dead_ends", []):
		_get_out(c)                     # the road ends here, or is shut: on by foot
		return
	gone["fled" if broken else "left"] += 1
	_away(c)


func _away(c: Car) -> void:
	_release(c)
	if c.park != "" and _parking.has(c.park):
		_parking[c.park] = ""
	if _people:
		if c.driver != "":
			_people.left_by_car(c.driver)
		for r in c.riders:
			_people.left_by_car(r)
	cars.erase(c.id)
	all.erase(c)
	_body.take(c.id)


# --- Bodies, noise, damage -------------------------------------------------------------------------------------------

## Whoever stands right before the front: thrown at speed, in the way at a crawl. Gives how many hold the car up.
func _bodies_in_front(c: Car, v: float, _mood: int) -> int:
	var reach := c.half + 0.35 + v * 0.16
	var n := 0
	for id in _infected:
		var e: Dictionary = _infected[id]
		var r: Vector2 = e.at - c.at
		if r.length_squared() > (reach + 1.0) * (reach + 1.0):
			continue
		var f := r.dot(c.nose)
		if f < c.half - 0.8 or f > reach or absf(c.nose.cross(r)) > c.wide + 0.35:
			continue
		if v > _d.throw_speed:
			_strike(c, id, v, e.at, true)
		elif e.get("up", true):
			n += 1
	if _people and v > _d.throw_speed:
		for p in _people.all:
			if p.state != "up" and p.state != "held" or _struck.get(p.id, -9.0) > _time - 1.5:
				continue
			var r: Vector2 = p.at - c.at
			if r.length_squared() < reach * reach and r.dot(c.nose) > c.half - 0.8 and absf(c.nose.cross(r)) < c.wide + 0.2:
				_strike(c, p.id, v, p.at, false)
	return n


func _strike(c: Car, id: String, v: float, at: Vector2, infected: bool) -> void:
	if _struck.get(id, -9.0) > _time - 1.5:
		return
	_struck[id] = _time
	gone.struck += 1
	var side := signf(c.nose.cross(at - c.at))
	var way := (c.nose + Vector2(-c.nose.y, c.nose.x) * side * 0.5).normalized()
	if infected:
		if _parts.has("struck"):
			_parts.struck.call(id, v, way)
	else:
		_people.struck(id, v, way)
	_noise("thud", at, 18.0, c.id)
	if _people:
		# Whoever is knocked down like that and gets up again isn't well
		_people.witness(at, _d.struck_seen, 18.0)
		if c.driver != "" and not c.hero:
			_people.fright(c.driver, _d.struck_seen, at)
	c.slow_until = _time + 0.5
	hit(c.id, v * _d.body_hurt * (soft if infected else 1.0))


func _look_after(c: Car, dt: float) -> void:
	if c.flashes != 0.0:
		if c.flashes < 0.0 and _parts.has("heroes") and _parts.heroes.call().any(func(h): return h.at.distance_to(c.at) < 75.0 and (h.at - c.at).dot(c.nose) > 0.0):
			c.flashes = _time + 1.6
		c.dark = c.flashes > 0.0 and fposmod(c.flashes - _time, 0.8) > 0.4 and _time < c.flashes
		if c.flashes > 0.0 and _time >= c.flashes:
			c.flashes = 0.0
	if c.mode == "starting" and _time >= c.turns and _time < c.ready_at and not c.engine:
		c.turns = _time + 2.5           # a cold engine: everybody hears it, again and again
		_noise("start", c.at, _d.loud.start, c.id)
	if c.mode == "starting" and _time >= c.ready_at:
		c.engine = true
		if c.hero:
			c.mode = "ready"
		else:
			if c.park != "":
				_parking[c.park] = ""
				c.park = ""
			_drive_off(c)
	if _time >= c.next_noise and (c.engine or _time < c.alarm_until or _time < c.horn):
		c.next_noise = _time + 1.5
		if _time < c.alarm_until:
			_noise("alarm", c.at, _d.loud.alarm, c.id)
		elif _time < c.horn and c.mode == "left":
			_noise("horn", c.at, _d.loud.horn, c.id)
		elif c.engine:
			_noise("engine", c.at, _d.loud.engine if c.speed > 1.0 else _d.loud.idle, c.id)
	if c.driver == "" and c.riders.is_empty():
		return
	if absf(c.speed) > 1.5:
		c.pull = 0.0
		return
	var n := 0
	var who := ""
	for id in _infected:
		var e: Dictionary = _infected[id]
		if e.get("up", true):
			var r: Vector2 = e.at - c.at
			if absf(r.dot(c.nose)) < c.half + 1.1 and absf(c.nose.cross(r)) < c.wide + 1.1:
				n += 1
				who = id
	if n == 0:
		c.pull = maxf(0.0, c.pull - dt)
		return
	if _people and not c.hero:
		_people.fright(c.driver, 60.0 * dt, c.at)
	c.pull += dt * n
	if c.pull < float(_d.kinds[c.kind].get("pull", 5.0)):
		return
	c.pull = 0.0
	if c.hero:
		if _parts.has("dragged"):
			_parts.dragged.call(c.driver, c.id, who)
	elif c.driver != "" and _people:
		_get_out(c, who)
	elif not c.riders.is_empty() and _parts.has("dragged"):
		_parts.dragged.call(c.riders[0], c.id, who)


## From a parking place: to whatever end of the road can be reached from there.
func _drive_off(c: Car) -> void:
	var outs: Array = _net.get("out", []).duplicate()
	var n := _dice.randi() % maxi(outs.size(), 1)
	outs = outs.slice(n) + outs.slice(0, n)
	if broken and _net.has("flee"):
		outs.push_front(_net.flee)
	for o in outs:
		if _to(c, o):
			return
	_get_out(c)


## Rounds, blows, crashes.
func hit(car: String, hurt: float, _by := "") -> void:
	var c: Car = cars.get(car)
	if c == null or c.state == "burnt":
		return
	c.health = maxf(0.0, c.health - hurt)
	if c.health <= 0.0:
		c.state = "burnt"
		c.engine = false
		c.alarm_until = 0.0
		c.players = false
		_noise("crash", c.at, _d.loud.crash, c.id)
		if c.driver != "" and not c.hero:
			_get_out(c)
		c.engine = false
		if c.hero:
			_body.stop(c.id)
			c.mode = "ready"
			c.path = PackedVector2Array()
	elif c.health < 55.0:
		c.state = "damaged"
	if c.alarm and c.driver == "" and c.state != "burnt":
		bump(car)


## Somebody knocks against a standing car: one with an alarm tells everybody.
func bump(car: String) -> void:
	var c: Car = cars.get(car)
	if c and c.alarm and c.driver == "" and _time >= c.alarm_until and c.state != "burnt":
		c.alarm_until = _time + _between(_d.alarm_seconds)
		c.next_noise = 0.0


func _noise(kind: String, at: Vector2, loud: float, by: String) -> void:
	if _parts.has("noise"):
		_parts.noise.call(kind, at, loud, by)


# --- What others ask -------------------------------------------------------------------------------------------------

func is_road(at: Vector2) -> bool:
	for r in _road:
		if r.has_point(at):
			return true
	return false


## Would somebody who steps from `at` towards `way` get before a car within `soon` seconds?
func comes(at: Vector2, way: Vector2, soon := 2.6) -> bool:
	for c in all:
		if c.mode != "drive" or c.speed < 1.0:
			continue
		var r := at - c.at
		var reach := c.speed * soon + c.half + 1.5
		if r.length_squared() > reach * reach:
			continue
		var f := r.dot(c.nose)
		if f < -c.half or f > reach:
			continue
		var side := c.nose.cross(r)
		var toward := c.nose.cross(way)
		# Already in its way: better go on. Else only if the steps lead there.
		if absf(side) > c.wide + 0.4 and absf(side) < c.wide + 3.2 and signf(toward) != signf(side) and absf(toward) > 0.3:
			return true
	return false


## Cars with somebody in them, as the infected see them.
func prey() -> Dictionary:
	var out := {}
	for c in all:
		if c.driver != "" or not c.riders.is_empty():
			out[c.id] = {"at": c.at, "loud": (_d.loud.engine if c.engine else 3.0), "kind": "car"}
	return out


## For the view: what somebody sees who looks at this car.
func seen(id: String) -> Dictionary:
	var c: Car = cars.get(id)
	if c == null:
		return {}
	return {"kind": "car", "look": c.look, "at": c.at, "facing": c.facing, "speed": c.speed, "state": c.state, "engine": c.engine, "lights": c.engine and not c.dark,
			"doors": c.doors, "alarm": _time < c.alarm_until, "horn": _time < c.horn, "sits": _sits(c),
			"name": _d.kinds[c.kind].label, "players": c.players, "lacks": c.needs != "", "brakes": c.mode == "drive" and c.allowed < c.speed - 0.3}


func _sits(c: Car) -> Array:
	var out := [c.driver]
	out.append_array(c.riders)
	return out if out != [""] else []


## The car a person came with and may still drive.
func car_of(who: String) -> String:
	for c in all:
		if c.owner == who and c.mode == "parked" and c.driver == "" and c.state != "burnt":
			return c.id
	return ""


## Which car somebody sits in, or "".
func sits_in(who: String) -> String:
	for c in all:
		if c.driver == who or c.riders.has(who):
			return c.id
	return ""


# --- Getting in and driving, for players and townspeople -------------------------------------------------------------

## `how`: "drive" or "in". Gives "" or a sentence why not. The caller has walked there already.
func board(who: String, car: String, how: String, hero := true) -> String:
	var c: Car = cars.get(car)
	if c == null:
		return "There is no car."
	if hero and not c.players:
		return "It's locked."
	if c.state == "burnt":
		return "There is nothing left of it."
	if absf(c.speed) > 0.5:
		return "It is moving."
	if c.driver == who or c.riders.has(who):
		return ""
	if how == "drive":
		if c.driver != "":
			return "Somebody sits at the wheel."
		c.driver = who
		c.hero = hero
		c.doors = false
		if hero:
			c.mode = "ready" if c.engine else "off"
			c.goal = ""
			if c.park != "":
				_parking[c.park] = ""
				c.park = ""
			return ""
		return start(who)
	if c.riders.size() >= c.seats - 1:
		return "It is full."
	c.riders.append(who)
	return ""


## From another seat to the wheel, if nobody sits there. "" or why not.
func take_wheel(who: String) -> String:
	var c: Car = cars.get(sits_in(who))
	if c == null or c.driver != "" or not c.riders.has(who):
		return "You aren't at the wheel."
	c.riders.erase(who)
	var no := board(who, c.id, "drive")
	if no != "":
		c.riders.append(who)
	return no


## Turns the key. It takes a while and everybody hears it.
func start(who: String) -> String:
	var c := _driven_by(who)
	if c == null:
		return "You aren't at the wheel."
	if c.state == "burnt":
		return "This car is finished. Get out and walk"
	if c.engine and c.mode != "off" and c.mode != "parked":
		return ""
	if not c.fuel:
		return "The tank is empty."
	if c.needs != "":
		return lacks(who, c.id)
	if c.mode == "starting":
		return ""
	c.mode = "starting"
	c.ready_at = _time + start_seconds(c.id)
	if not c.engine:
		c.turns = _time + 2.5
		_noise("start", c.at, _d.loud.start, c.id)
	return ""


func lacks(_who: String, car: String) -> String:
	return "No %s." % str(_things.get(cars[car].needs, {}).get("name", cars[car].needs)).to_lower()


func start_seconds(car: String) -> float:
	var c: Car = cars[car]
	if c.cold > 0.0 and not c.engine:
		return c.cold
	return 0.3 if c.engine else _d.kinds[c.kind].start * (2.5 if c.state == "damaged" else 1.0)


## The driver stops where the car is.
func brake(who: String) -> void:
	var c := _driven_by(who)
	if c and c.path.size() > 1:
		c.brakes = true


func turn_off(who: String) -> void:
	var c := _driven_by(who)
	if c and c.hero:
		_body.stop(c.id)
		c.engine = false
		c.mode = "off"
		c.path = PackedVector2Array()


func honk(who: String) -> void:
	var c := _driven_by(who)
	if c:
		c.horn = _time + 0.7
		_noise("horn", c.at, _d.loud.horn, c.id)


## Gets out. Gives the place beside the car, or INF as long as it drives too fast.
func get_out(who: String) -> Vector2:
	var id := sits_in(who)
	if id == "":
		return Vector2.INF
	var c: Car = cars[id]
	if absf(c.speed) > 2.0:
		return Vector2.INF
	if c.driver == who:
		c.driver = ""
		c.hero = false
		_body.stop(c.id)
		c.path = PackedVector2Array()
		c.marks = []
		c.speed = 0.0
		c.mode = "left"
		_release(c)
		return _door(c)
	var n := c.riders.find(who)
	c.riders.remove_at(n)
	return _door(c, n, 1.0)


func _driven_by(who: String) -> Car:
	for c in all:
		if c.driver == who:
			return c
	return null


## The driver's click. Near and in the open it goes there straight, further on along the roads.
func drive_to(who: String, at: Vector2) -> String:
	var c := _driven_by(who)
	if c == null:
		return "You aren't at the wheel."
	if c.mode == "off" or c.mode == "parked" or c.mode == "left" and not c.engine:
		return start(who)
	if c.mode == "starting":
		return "It isn't running yet."
	if c.state == "burnt":
		return "There is nothing left of it."
	var line := _steer(c, c.at, c.facing, at)
	var back := false
	if line.is_empty() and c.at.distance_to(at) < 16.0:
		line = _steer(c, c.at, c.facing + PI, at)
		back = not line.is_empty()
	c.then = Vector2.INF
	short_way.erase(c.id)
	if not back and _nose_stuck(c):		# out of there first, as anybody would
		var out := _straight_back(c, 7.0)
		if out.size() > 2:
			line = out
			back = true
			c.then = at
		else:
			return "Stuck. Get out, another car stands behind you."
	if line.is_empty():
		line = _by_road(c, at)
	if line.size() < 2:		# in the middle of a crossing no road begins: a little ahead, and on from there
		for far in [20.0, 12.0]:
			if line.size() < 2 and c.at.distance_to(at) > far + 4.0:
				line = _steer(c, c.at, c.facing, c.at.move_toward(at, far))
				c.then = at
	if line.size() < 2:
		c.then = Vector2.INF
		return "No way for a car."
	c.path = line
	c.on = PackedInt32Array()
	c.lim = PackedFloat32Array()
	var fastest := float(_net.get("players", 12.0))		# long roads through open land may say more
	for i in line.size():
		c.on.append(-1)
		var bend := 0.0
		if i > 0 and i < line.size() - 1:
			bend = absf((line[i] - line[i - 1]).angle_to(line[i + 1] - line[i]))
		c.lim.append(clampf(fastest - bend * 22.0, 4.0, fastest))
	c.marks = []
	_release(c)
	_begin(c)
	if back:
		c.mode = "back"
		_body.drive(c.id, Array(line), -3.0)
	return ""


## The curve a car can really drive to a place. [] if something stands there or it can't turn so tightly.
func _steer(c: Car, from: Vector2, facing: float, to: Vector2) -> PackedVector2Array:
	var line := PackedVector2Array([from])
	var most := 1.0 / float(_d.kinds[c.kind].get("bow", 5.0))
	var p := from
	var f := facing
	for i in 60:
		var d := to - p
		if d.length() < 1.1:
			line.append(to)
			return line
		f += clampf(wrapf(d.angle() - f, -PI, PI), -most, most)
		p += Vector2.from_angle(f)
		for r in _solid:
			if r.grow(c.wide + 0.15).has_point(p):
				return PackedVector2Array()
		line.append(p)
	return PackedVector2Array()


func _by_road(c: Car, at: Vector2) -> PackedVector2Array:
	var a: Dictionary = roads.nearest(c.at, c.nose)
	if a.piece < 0:
		return PackedVector2Array()
	var pa = roads.pieces[a.piece]
	var s0 := minf(a.s + clampf(a.off * 2.5, 6.0, 14.0), pa.length)
	var best := _on_from(c, _along_lanes(c, PackedVector2Array([c.at]), a.piece, s0, at))
	if best.is_empty() and pa.back >= 0:
		# Only the other way leads there: turn round, as tightly as the place allows
		var back = roads.pieces[pa.back]
		var s1 := _place_on(pa.back, c.at)
		for on in [0.0, 5.0, 10.0, 16.0, 24.0]:
			if s1 + on > back.length - 1.0:
				break
			var turn := _steer(c, c.at, c.facing, roads.on(back.points, back.far, s1 + on))
			if turn.is_empty():
				continue
			best = _along_lanes(c, turn, pa.back, s1 + on + 3.0, at)
			if not best.is_empty():
				break
	return best


## In a bend between two lanes the way begins with the end of the lane that lies behind: without that, or a click in a bend
## would send the car back.
func _on_from(c: Car, line: PackedVector2Array) -> PackedVector2Array:
	if line.size() < 3 or (line[1] - c.at).dot(c.nose) > 0.0:
		return line
	var best := 0
	var least := 5.0
	for i in range(1, mini(16, line.size() - 1)):
		var far := Geometry2D.get_closest_point_to_segment(c.at, line[i], line[i + 1]).distance_to(c.at)
		if far < least and (line[i + 1] - line[i]).dot(c.nose) > 0.0:
			least = far
			best = i + 1
	while best > 0 and best < line.size() - 1 and (line[best].distance_to(c.at) < 4.0 or (line[best] - c.at).dot(c.nose) < 0.0):
		best += 1
	return line if best == 0 else PackedVector2Array([c.at]) + line.slice(best)


## On from what is there already, from `s0` on a lane, to a place near a road.
func _along_lanes(c: Car, so_far: PackedVector2Array, from: int, s0: float, at: Vector2) -> PackedVector2Array:
	var best := PackedVector2Array()
	var b: Dictionary = roads.nearest(at)
	if b.piece < 0:
		return best
	var side := false
	# Of the two sides of the road the one that is reached sooner
	for lane in [b.piece, roads.pieces[b.piece].back]:
		if lane < 0:
			continue
		var s1 := _place_on(lane, at)
		var line := so_far.duplicate()
		var pf = roads.pieces[from]
		if lane == from and s1 > s0:
			for i in pf.points.size():
				if pf.far[i] > s0 and pf.far[i] < s1 - 3.0:
					line.append(pf.points[i])
		else:
			var lanes := _keep_to_main(c, from, lane, at)
			if lanes.is_empty():
				continue
			for k in lanes.size():
				var p = roads.pieces[lanes[k]]
				for i in p.points.size():
					if k == 0 and p.far[i] < s0 or k == lanes.size() - 1 and p.far[i] > s1 - 3.0 or k > 0 and i == 0:
						continue
					line.append(p.points[i])
		if line.size() > 1:
			var tail := _steer(c, line[-1], (line[-1] - line[-2]).angle(), at)
			for i in range(1, tail.size()):
				line.append(tail[i])
			if best.is_empty() or roads.lengths(line)[-1] < roads.lengths(best)[-1]:
				best = line
				side = short_way.has(c.id)
	short_way.erase(c.id)
	if side:
		short_way[c.id] = true
	return best


## Side streets are full of infected, so a player's car stays on main roads as long as it can, unless that is more than half as
## long again. Then it takes the short way, and its card says so. To a place nearby it goes as it was told, through any street.
func _keep_to_main(c: Car, from: int, lane: int, at: Vector2) -> Array:
	short_way.erase(c.id)
	var short: Array = roads.way(from, lane)
	if short.is_empty() or c.at.distance_to(at) < NEARBY:
		return short
	for side in [6.0, 2.5]:
		var main: Array = roads.way(from, lane, side)
		if roads.long(main) <= roads.long(short) * 1.5:
			return main
	if short.any(func(n): return not roads.pieces[n].main and roads.pieces[n].length > 40.0):
		short_way[c.id] = true
	return short


## Whoever hangs on to it lets go for a moment.
func fright_off(car: String) -> void:
	if cars.has(car):
		cars[car].pull = 0.0


# --- A copy, for when a stretch begins again -------------------------------------------------------------------------

const KEPT := ["broken", "shut", "gone", "_time", "_n", "_made", "_held", "_asks", "_parking", "_next_in", "_next_out", "_more", "_lines", "_struck", "trips", "trips_at", "stranded"]


func unfit(from: Dictionary, exact: bool) -> String:
	var no: String = _people._unfit(self, from, "cars", Car.new(), exact)
	if no == "" and from.cars.any(func(c): return not _d.kinds.has(c.kind)):
		no = "a car of no kind"
	if no == "" and _far_ones != null:
		no = _far_ones.unfit(from)
	return no


func save(exact := false) -> Dictionary:
	var out := {"dice": _dice.state, "cars": all.map(func(c): return _people.copy_of(c))}
	for k in KEPT:
		var v = get(k)
		out[k] = v.duplicate(true) if v is Dictionary or v is Array else v
	if exact:
		out.infected = _infected.duplicate(true)
	return out


func put_back(from: Dictionary, exact := false) -> void:
	for c in all:
		if not exact:
			_body.take(c.id)
	all = []
	cars = {}
	_dice.state = from.dice
	for k in KEPT:
		var v = from[k]
		set(k, v.duplicate(true) if v is Dictionary or v is Array else v)
	if exact:
		_infected = from.infected.duplicate(true)
	for e in from.cars:
		var c := Car.new()
		_people.fill(c, e)
		if exact:
			all.append(c)
			cars[c.id] = c
			continue
		if c.hero:
			c.hero = false
			c.driver = ""
			c.mode = "left"
			c.speed = 0.0
			c.path = PackedVector2Array()
		c.riders = c.riders.filter(func(r): return _people.by_id.has(r))
		all.append(c)
		cars[c.id] = c
		_body.put(c.id, "car", c.at, c.facing, c.look)
		if c.mode == "drive" and c.path.size() > 1:
			_anew(c)


# --- For the scene's course ------------------------------------------------------------------------------------------

## One more car that comes in at a point of the net and wants to go to another.
func bring(kind: String, from: String, goal: String, flash := false) -> void:
	var c := _put_on_road(false, kind, from, goal)
	if c and flash:
		c.flashes = -1.0


## One that nobody steers: drives straight from here to there, whatever is in the way, and stays where it stops.
func ride(id: String, kind: String, from: Vector2, to: Vector2, speed: float) -> void:
	var c := _make(id, kind, from, (to - from).angle())
	c.engine = true
	c.mode = "wild"
	c.last = from
	c.speed = speed
	_body.drive(id, [from, to], speed)


func stands(id: String) -> void:
	var c: Car = cars.get(id)
	if c:
		c.mode = "left"
		c.speed = 0.0
		c.engine = false
		c.doors = true


func change(car: String, what: Dictionary) -> void:
	var c: Car = cars.get(car)
	if c == null:
		return
	if what.has("fuel"):
		c.fuel = what.fuel
	if what.has("needs"):
		c.needs = what.needs
	if what.has("players"):
		c.players = what.players
	if what.has("alarm"):
		c.alarm = true
		bump(car)
	if what.has("goal") and c.driver != "" and not c.hero:
		_to(c, what.goal)
