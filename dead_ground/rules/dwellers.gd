extends RefCounted
## Who lives in the houses of the large land (docs/CITIES.md, "Who lives there"). Only for a scene with cities.
## A house and its number say who lives in it, the same in every game. As its block wakes they are at home, as it falls asleep they
## go with it. Kept is only who isn't there any more. What they do about anything is up to people.gd: to it they are people with
## a home that they know, so they hide there, and run to a neighbour if somebody comes in.

const LOOK := 10             # ticks between two looks at which blocks are awake
const PLOTS := 1             # houses that are filled in one tick
const STEP := 0.5            # metres between two places that are tried in a room
const OPENS := 1.5           # metres from a door of their own at which they open it

static var library

var homes := {}              # house -> {"rect", "hide", "stands": [], "doors": [], "out": Vector2 or null, "block"}: of blocks that are awake
var gone := {}               # who isn't there any more -> true

var _w
var _people
var _d := {}
var _cities := {}            # city -> {block: {"plots", ...}}
var _blocks := {}            # block -> its houses, for those that are filled or being filled
var _waits: Array = []       # [block, plot] still to fill
var _swung := {}             # door that one of them opened -> since when nobody stood in it


func setup(w, people) -> void:
	_w = w
	_people = people
	_d = w.lib.json("data/dwellers")
	people.dwellers = self


func tick() -> void:
	if (_w.turn + 7) % LOOK == 0:
		_wake_and_sleep()
	for i in PLOTS:
		if _waits.is_empty():
			break
		var next: Array = _waits.pop_front()
		_fill(next[0], next[1])
	if _w.turn % 3 == 0:
		_doors()
	if _w.turn % LOOK == 0:
		_speak()
	_ring()


## At the beginning nobody has to see how they come.
func all_at_once() -> void:
	_wake_and_sleep()
	while not _waits.is_empty():
		var next: Array = _waits.pop_front()
		_fill(next[0], next[1])


# ---------------------------------------------------------------- blocks

func _wake_and_sleep() -> void:
	for e in _w.scene.land.places:
		if not e.has("city"):
			continue
		var there: bool = _w.s.places[e.id].is == "awake"
		if there and not _blocks.has(e.id):
			_blocks[e.id] = []
			for p in _all_of(e):
				if p.has("spread") or _lives(p) > 0 or int(_tale(p).get("who", 0)) > 0:
					_waits.append([e.id, p])
		elif not there and _blocks.has(e.id):
			_leave(e.id)


func _plots(city: String, block: String) -> Array:
	if not _cities.has(city):
		_cities[city] = _w.lib.of("rules/plots").by_block(_w.lib.json_kept("data/land/" + city))
	return _cities[city].get(block, {}).get("plots", [])


## The houses of a block, and whoever stands out of doors there (dev/make_tales.py).
func _all_of(e: Dictionary) -> Array:
	var out: Array = _plots(e.city, e.id).duplicate()
	if e.city == "country":
		var r := Rect2(e.size[0], e.size[1], e.size[2] - e.size[0], e.size[3] - e.size[1])
		out.append_array(_w.lib.json_kept("data/tales").outside.filter(func(o): return r.has_point(_v(o.at))))
	return out


func _tale(plot: Dictionary) -> Dictionary:
	return _w.lib.json_kept("data/tales").houses.get(plot.id, {})


func _leave(block: String) -> void:
	_waits = _waits.filter(func(x): return x[0] != block)
	for id in _blocks[block]:
		var h: Dictionary = homes[id]
		for one in h.who:
			var p = _people.by_id.get(one)
			if p == null or p.state in ["down", "held", "car"] or p.bitten or p.health < 60.0:
				gone[one] = true          # dead, risen, or driven away
			if p != null and (p.state == "car" or _w.s.heroes.values().any(func(o): return o.at.distance_to(p.at) < 60.0)):
				gone[one] = true          # still beside a player, so they go on without their house
				p.home = ""
			else:
				_people.unsettle(one)
		homes.erase(id)
	_blocks.erase(block)


## Somebody who has moved in with neighbours has their home there now. If that house goes, they go with it.
func moved(who: String, to: String) -> void:
	for h in homes.values():
		h.who.erase(who)
	homes[to].who.append(who)


# ---------------------------------------------------------------- one house

func _dice(plot: Dictionary, about: String) -> float:
	return absi(hash("%s %s" % [about, plot.number])) % 10000 / 10000.0


func _share(plot: Dictionary) -> float:
	if _d.quarters.has(plot.quarter):
		return _d.quarters[plot.quarter]
	var lost := float(plot.lost)
	var last: Array = _d.share[0]
	for s in _d.share:
		if lost <= s[0]:
			return lerpf(last[1], s[1], inverse_lerp(last[0], s[0], lost)) if s[0] > last[0] else float(s[1])
		last = s
	return float(last[1])


## How many live there. 0 for a house that is no home, or that people have left.
func _lives(plot: Dictionary) -> int:
	if not _d.homes.has(plot.plan) or _share(plot) < 1.0 and (_w.lib.of("rules/plots").age(plot) != "lived" or _dice(plot, "home") >= _share(plot)):
		return 0
	var n: Array = _d.homes[plot.plan]
	return int(n[0]) + int(_dice(plot, "many") * (int(n[1]) - int(n[0]) + 1))


func _fill(block: String, plot: Dictionary) -> void:
	if _people.all.size() >= int(_d.most):
		return
	if plot.has("spread"):
		_stand_there(block, plot)
		return
	var tale := _tale(plot)
	var house: Dictionary = _w.lib.of("rules/plots").house(_w.lib, plot)
	var b: Dictionary = house.buildings[0]
	var rect := Rect2(b.rect[0], b.rect[1], b.rect[2], b.rect[3])
	var dice := RandomNumberGenerator.new()
	dice.seed = int(plot.number) * 31 + 5
	var flats := {}                  # who lives in which part: in a block of flats every flat is a home
	for r in b.rooms:
		var part: String = r.id.substr(0, 6) if r.id.begins_with("flat_") else ""
		if part == "" and b.rooms.any(func(o): return o.id.begins_with("flat_")):
			continue                 # the stairs are nobody's
		if not flats.has(part):
			flats[part] = []
		flats[part].append(Rect2(r.rect[0], r.rect[1], r.rect[2], r.rect[3]))
	for part in flats:
		var id: String = plot.id + ("" if part == "" else "_" + part)
		var told: bool = not tale.is_empty() and part in ["", "flat_1"]
		var many: int = int(tale.who) if told else _lives(plot)
		if many == 0:
			continue
		var stands := []
		for r in flats[part]:
			stands.append_array(_places(r, house, dice))
		if stands.is_empty():
			continue
		var area: Rect2 = flats[part].reduce(func(a, r): return a.merge(r), flats[part][0])
		var doors := []
		for d in house.doors:
			doors.append(d.id)
		# as far from the doors and windows as it goes
		var hide: Vector2 = stands[0]
		var best := -1.0
		for at: Vector2 in stands:
			var least := INF
			for x in house.doors + house.windows:
				least = minf(least, at.distance_to(Geometry2D.get_closest_point_to_segment(at, _v(x.from), _v(x.to))))
			if least > best:
				best = least
				hide = at
		# the doors of the other flats are none of theirs
		var others: Array = doors.filter(func(d): return d.contains("_flat_") and not d.ends_with("_" + part))
		var h := {"others": others, "rect": area, "house": rect, "hide": hide, "stands": stands, "doors": doors, "out": _yard(plot, house, rect), "block": block, "who": [], "lines": tale.lines if told else [], "said": -1000.0,
			"rings": tale.get("rings") if told else null, "lamp_out": plot.id + "_lamp" if told and tale.get("lamp", {}).get("out", false) else ""}
		homes[id] = h
		_blocks[block].append(id)
		for i in many:
			var one := "%s_who%d" % [id, i]
			if gone.has(one) or _people.by_id.has(one):
				continue
			h.who.append(one)
			_people.settle(one, stands[i % stands.size()], id, _day(h, i, dice), "%s_who%d" % [id, i ^ 1] if (i ^ 1) < many and not gone.has("%s_who%d" % [id, i ^ 1]) else "")


## People who stand somewhere out of doors, in rows, and look to where the road comes from.
func _stand_there(block: String, o: Dictionary) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(o.id)
	var size := _v(o.spread)
	var rect := Rect2(_v(o.at) - size * 0.5, size)
	var h := {"others": [], "rect": rect, "house": rect.grow(1.5), "hide": _v(o.at), "stands": [], "doors": [], "out": null, "block": block, "who": [], "lines": o.lines, "said": -1000.0, "rings": null, "lamp_out": ""}
	for i in 200:
		if h.stands.size() >= int(o.count):
			break
		var at: Vector2 = rect.position + Vector2(dice.randf() * size.x, dice.randf() * size.y)
		if _w.body.is_free(at) and h.stands.all(func(x): return x.distance_to(at) > 1.1):
			h.stands.append(at)
	if h.stands.is_empty():
		return
	homes[o.id] = h
	_blocks[block].append(o.id)
	for i in h.stands.size():
		var one := "%s_who%d" % [o.id, i]
		if gone.has(one) or _people.by_id.has(one):
			continue
		h.who.append(one)
		_people.settle(one, h.stands[i], o.id, [{"do": "sit" if o.has("sits") else "stand", "at": [h.stands[i].x, h.stands[i].y], "seconds": [60, 120], "where": "home"}.merged({"facing": o.sits} if o.has("sits") else {})], "", o.get("look", {}))


## The first of them says what there is to say once somebody comes near.
func _speak() -> void:
	for id in homes:
		var h: Dictionary = homes[id]
		if h.lines.is_empty() and h.said < 0.0 and not h.doors.is_empty():
			_welcome(h)
		if h.lines.is_empty() or _w.time < h.said + float(_d.says_again):
			continue
		for one in h.who:
			var p = _people.by_id.get(one)
			if p != null and p.state == "up" and p.mood < 2 and _w.s.heroes.values().any(func(o): return o.at.distance_to(p.at) < float(_d.says_from) and _w.body.sees(p.at, o.at)):
				h.said = _w.time
				_people._say(p, h.lines[0])
				if h.lamp_out != "":
					_w.lib.of("rules/light").switch(_w, h.lamp_out, false)
				break


## A bell, always the same beat, as long as somebody in that house is alive. Only players hear it as a noise: the infected are there already.
func _ring() -> void:
	for id in homes:
		var r = homes[id].rings
		if r != null and _w.turn % int(float(r.every) * 20.0) == 0 and homes[id].who.any(func(one): return _people.by_id.has(one) and _people.by_id[one].state in ["up", "inside"]):
			_w.noise.only_players(_w, r.what, homes[id].house.get_center(), float(r.loud))


## Once, to a player who stands in their home, while everybody there is calm.
func _welcome(h: Dictionary) -> void:
	if not _w.s.heroes.values().any(func(o): return o.state == "up" and h.rect.has_point(o.at)):
		return
	var all: Array = h.who.map(func(one): return _people.by_id.get(one)).filter(func(p): return p != null and p.state == "up")
	if all.is_empty() or all.any(func(p): return p.mood >= 1):
		return
	h.said = _w.time
	_people._say(all[0], _d.inside[absi(hash(all[0].id)) % _d.inside.size()])


## Places in a room where somebody can stand: not in the furniture and not in a door.
func _places(room: Rect2, house: Dictionary, dice: RandomNumberGenerator) -> Array:
	var free := []
	var r := room.grow(-0.7)
	var x := r.position.x
	while x <= r.end.x:
		var z := r.position.y
		while z <= r.end.y:
			var at := Vector2(x, z)
			z += STEP
			if house.props.any(func(p): return p.get("blocks", "") != "" and Rect2(p.at[0] - p.size[0] * 0.5, p.at[1] - p.size[1] * 0.5, p.size[0], p.size[1]).grow(0.45).has_point(at)):
				continue
			if house.doors.any(func(d): return at.distance_to(Geometry2D.get_closest_point_to_segment(at, _v(d.from), _v(d.to))) < 0.9):
				continue
			free.append(at)
		x += STEP
	var out := []
	for i in 12:
		if free.is_empty() or out.size() >= 4:
			break
		var at: Vector2 = free[dice.randi() % free.size()]
		if out.all(func(o): return o.distance_to(at) > 1.3):
			out.append(at)
	return out


## A place behind the house where somebody fetches wood or smokes, if none of them walk there. null for none.
func _yard(plot: Dictionary, house: Dictionary, rect: Rect2):
	if _dice(plot, "yard") >= float(_d.yard):
		return null
	var back = null
	for d in house.doors:
		if d.id.ends_with("_back"):
			back = (_v(d.from) + _v(d.to)) * 0.5
	if back == null:
		return null
	var p: Vector2 = back
	var out := Vector2(-1 if p.x < rect.get_center().x else 1, 0) if minf(absf(p.x - rect.position.x), absf(p.x - rect.end.x)) < 0.6 else Vector2(0, -1 if p.y < rect.get_center().y else 1)
	var at := p + out * 2.4
	for l in _w.scene.get("crowd", []):
		for i in l.along.size() - 1:
			if at.distance_to(Geometry2D.get_closest_point_to_segment(at, _v(l.along[i]), _v(l.along[i + 1]))) < float(_d.keep_off):
				return null
	if not _w.body.is_free(at) or not _w.body.is_free(p + out * 1.2):
		return null
	return at


## What they go about: about the rooms, by the window, one of them now and then into the yard.
func _day(h: Dictionary, i: int, dice: RandomNumberGenerator) -> Array:
	var out := []
	for k in h.stands.size():
		var at: Vector2 = h.stands[(k + i) % h.stands.size()]
		out.append({"do": "talk" if dice.randf() < 0.4 else "stand", "at": [at.x, at.y], "seconds": [15, 50], "where": "home"})
	if i == 0 and h.out != null:
		out.append({"do": "stand", "at": [h.out.x, h.out.y], "seconds": [12, 30], "where": "home"})
	return out


func day(h: Dictionary) -> Array:
	return h.stands.map(func(at): return {"do": "stand", "at": [at.x, at.y], "seconds": [15, 50], "where": "home"})


# ---------------------------------------------------------------- their doors

## Where to go next on the way to hide in `h`: there, if a way leads there as the doors stand, or else before a shut door, which
## opens as they get there.
func on_the_way(p, h: Dictionary) -> Vector2:
	for i in 3:
		if _w.body.nearest(p.at, h.hide).distance_to(h.hide) < 0.7:
			return h.hide
		var best := INF
		var to: Vector2 = h.hide
		var opens := ""
		for door in h.doors + (_doors_at(p.at) if not h.house.has_point(p.at) else []):
			var d = _w.s.doors.get(door)
			if d == null or d.open or d.broken or door in h.others:
				continue
			var side: Vector2 = (d.to - d.from).normalized().orthogonal() * 0.8
			for before: Vector2 in [d.at + side, d.at - side]:
				if _w.body.nearest(p.at, before).distance_to(before) > 0.7:
					continue
				var cost: float = p.at.distance_to(before) + (d.at * 2.0 - before).distance_to(h.hide) + 30.0 * _people._toward(p, before)
				if cost < best:
					best = cost
					to = before
					opens = door
		if opens == "" or p.at.distance_to(to) > 0.9:
			return to
		_w.doors.swing(_w, opens, true, p.id, false)
		_swung[opens] = _w.time
	return h.hide


## Whoever is on the way through a door of the house opens it, and it falls shut behind them.
func _doors() -> void:
	for id in homes:
		var h: Dictionary = homes[id]
		for one in h.who:
			var p = _people.by_id.get(one)
			if p == null or p.state != "up" or not p.goes:
				continue
			for door in h.doors if h.house.grow(3.0).has_point(p.at) else _doors_at(p.at):
				var d = _w.s.doors.get(door)
				if d == null or d.open or d.broken or d.at.distance_to(p.at) > OPENS + d.from.distance_to(d.to) * 0.5:
					continue
				var side: float = (d.to - d.from).cross(p.at - d.from)
				if side * (d.to - d.from).cross(p.goal - d.from) < 0.0 and p.still > 0.1:
					_w.doors.swing(_w, door, true, one, p.mood < 2)
					_swung[door] = _w.time
					_people.again(p)
	for door in _swung.keys():
		var d = _w.s.doors.get(door)
		if d == null or not d.open or d.broken:
			_swung.erase(door)
		elif _people.all.any(func(p): return p.state != "inside" and p.at.distance_squared_to(d.at) < 2.2) or _w.doors.is_blocked(_w, door):
			_swung[door] = _w.time
		elif _w.time > _swung[door] + 1.2:
			_w.doors.swing(_w, door, false, "", true)
			_swung.erase(door)


## Of a neighbour's house that they are leaving.
func _doors_at(at: Vector2) -> Array:
	for o in homes.values():
		if o.house.grow(3.0).has_point(at):
			return o.doors
	return []


static func _v(a) -> Vector2:
	return a if a is Vector2 else Vector2(a[0], a[1])


# ---------------------------------------------------------------- a save

func save() -> Dictionary:
	return {"gone": gone.duplicate(), "homes": homes.duplicate(true), "blocks": _blocks.duplicate(true), "waits": _waits.map(func(x): return [x[0], x[1].id]), "swung": _swung.duplicate()}


## Before the people are put back. A save from before there were any begins with everybody at home.
func put_back(from: Dictionary) -> void:
	gone = from.get("gone", {}).duplicate()
	homes = from.get("homes", {}).duplicate(true)
	_blocks = from.get("blocks", {}).duplicate(true)
	_swung = from.get("swung", {}).duplicate()
	_waits = []
	for x in from.get("waits", []):
		for e in _w.scene.land.places:
			if e.id == x[0] and e.has("city"):
				for p in _all_of(e):
					if p.id == x[1]:
						_waits.append([e.id, p])


## What is wrong with a save, "" for nothing.
func unfit(from) -> String:
	if not from is Dictionary or ["gone", "homes", "blocks", "swung"].any(func(k): return not from.get(k) is Dictionary) or not from.get("waits") is Array:
		return "those who live there make no sense"
	if from.gone.size() > 6000 or from.homes.size() > 1000 or not library.of("rules/shape").sane(from):
		return "far too many live there"
	var blocks := {}
	for e in _w.scene.land.places:
		if e.has("city"):
			blocks[e.id] = true
	if not from.blocks.keys().all(func(b): return blocks.has(b) and from.blocks[b] is Array and from.blocks[b].all(func(h): return h is String and from.homes.has(h))):
		return "a block that isn't there"
	var like := {"rect": Rect2(), "house": Rect2(), "hide": Vector2.ZERO, "stands": [], "doors": [], "others": [], "block": "", "who": [], "lines": [], "said": 0.0}
	for h in from.homes.values():
		if not h is Dictionary or like.keys().any(func(k): return typeof(h.get(k)) != typeof(like[k])) or not (h.get("out") == null or h.out is Vector2):
			return "a home that makes no sense"
		if not h.lines.all(func(l): return l is Array and l.size() == 2 and l[0] is String and l[1] is String):
			return "a home that makes no sense"
		if not from.blocks.has(h.block) or h.stands.is_empty() or not h.stands.all(func(a): return a is Vector2) or not (h.doors + h.others + h.who).all(func(a): return a is String):
			return "a home that makes no sense"
	if not from.waits.all(func(x): return x is Array and x.size() == 2 and x[0] is String and x[1] is String and from.blocks.has(x[0])):
		return "a house that isn't there"
	if not from.swung.values().all(func(t): return t is float):
		return "a door that makes no sense"
	return ""
