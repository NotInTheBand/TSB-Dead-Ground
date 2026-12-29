extends RefCounted
## Turns "this plan, here, turned so" (data/land/<city>.json, made by dev/make_city.py) into what docs/BODY.md calls a
## scene: walls, windows, doors, props, spots. The same plot gives the same house on every computer, also what lies in it.

const LISTS := ["walls", "windows", "buildings", "doors", "props", "spots"]
const STREETS := {"main": "road", "street": "road", "lane": "road", "track": "yard"}

static var library


## A place inside a plan, on the land. `q`: quarter turns, 0 looks to the east.
static func turned(p: Vector2, q: int, mirror: bool) -> Vector2:
	if mirror:
		p.y = -p.y
	match q:
		1: return Vector2(-p.y, p.x)
		2: return -p
		3: return Vector2(p.y, -p.x)
	return p


## The ground that a plot's house covers.
static func rect_of(plan: Dictionary, plot: Dictionary) -> Rect2:
	var s := Vector2(plan.size[0], plan.size[1])
	if int(plot.turn) % 2 == 1:
		s = Vector2(s.y, s.x)
	return Rect2(Vector2(plot.at[0], plot.at[1]) - s * 0.5, s)


## Everything of one house, with ids that begin with the plot's.
static func house(lib, plot: Dictionary) -> Dictionary:
	var plan: Dictionary = lib.json_kept("data/plans")[plot.plan]
	var q := int(plot.turn)
	var m: bool = plot.get("mirror", false)
	var at := Vector2(plot.at[0], plot.at[1])
	var id: String = plot.id
	var out := {}
	for l in LISTS:
		out[l] = []
	var r := rect_of(plan, plot)
	var rooms := []
	for x in plan.rooms:
		var k := _rect(x.rect, at, q, m)
		rooms.append({"id": x.id, "rect": k})
	out.buildings.append({"id": id, "name": plot.get("called", plan.name), "rect": _list(r), "enter": plan.enter, "height": plan.height, "look": plan.look, "floors": plan.floors,
		"rooms": rooms, "front": q, "style": "%s_%d" % [plot.plan, int(plot.get("style", 0))]})
	for x in plan.walls:
		out.walls.append(_line(x, at, q, m))
	for x in plan.windows:
		var w := _line(x, at, q, m)
		w.building = id
		out.windows.append(w)
	for x in plan.doors:
		var d := _line(x, at, q, m)
		d.id = "%s_%s" % [id, x.id]
		d.merge({"open": false, "locked": false, "key": "", "bar": false})
		out.doors.append(d)
	for x in plan.props:
		var p: Dictionary = x.duplicate()
		p.id = "%s_%s" % [id, x.id]
		p.at = _place(x.at, at, q, m)
		if q % 2 == 1:		# never turned but laid the other way, so that whoever stands walls up needs no angles
			p.size = [x.size[1], x.size[0]]
		out.props.append(p)
	for i in plan.spots.size():
		var x: Dictionary = plan.spots[i]
		var s: Dictionary = x.duplicate()
		s.id = "%s_%s" % [id, x.id]
		s.at = _place(x.at, at, q, m)
		s.for_each_two = false
		if x.has("table"):
			s.holds = finds(lib, x.table, float(plot.get("lost", 0.0)), int(plot.get("number", 0)) + i * 7919)
			s.erase("table")
		out.spots.append(s)
	var tale = lib.json_kept("data/tales").get("houses", {}).get(id)
	if tale != null:
		for i in tale.looks.size():
			var l: Dictionary = tale.looks[i]
			out.spots.append({"id": "%s_tale_%d" % [id, i], "kind": "read", "at": _place(_beside(plan, l.by), at, q, m), "label": l.label, "seconds": 1, "holds": [], "for_each_two": false, "reads": l.reads})
		if not tale.holds.is_empty() and not out.spots.is_empty():
			out.spots[0].holds.append_array(tale.holds.duplicate(true))
		if tale.has("lamp"):		# somebody is there and wants to be found
			var fire: bool = tale.lamp.kind == "fire"
			out.lights = [{"id": id + "_lamp", "kind": tale.lamp.kind, "at": _place(_beside(plan, tale.lamp.by), at, q, m), "high": 0.6 if fire else 1.2, "reach": 5.0 if tale.lamp.kind == "candle" else 9.0, "from": id + "_lamp"}]
		if tale.get("nailed", false):
			for d in out.doors:
				d.locked = true
	return out


## Where in a plan one looks at something: "door" is beside the way in, seen from outside, otherwise the first prop of that kind.
## In a block of flats all of it is about No. 1.
static func _beside(plan: Dictionary, by: String) -> Array:
	if by != "door":
		for p in plan.props:
			if p.kind == by:
				# in front of it, on the side where the room is
				var middle := Vector2.ZERO
				for r in plan.rooms:
					if Rect2(r.rect[0], r.rect[1], r.rect[2], r.rect[3]).has_point(Vector2(p.at[0], p.at[1])):
						middle = Vector2(r.rect[0] + r.rect[2] * 0.5, r.rect[1] + r.rect[3] * 0.5)
				var to := middle - Vector2(p.at[0], p.at[1])
				if absf(to.x) / p.size[0] > absf(to.y) / p.size[1]:
					return [p.at[0] + signf(to.x) * (p.size[0] * 0.5 + 0.2), p.at[1]]
				return [p.at[0] + p.size[0] * 0.25, p.at[1] + signf(to.y) * (p.size[1] * 0.5 + 0.2)]
	for d in plan.doors:
		if d.id == "flat_1":
			return [d.to[0] + 0.5, d.to[1] + 0.35]
	return [plan.doors[0].to[0] + 0.4, plan.doors[0].to[1] + 0.6]


## How long ago people left a house: "lived" (an hour ago), "looted", or "snowed" (open for days). The same for everybody, and it
## changes nothing but the picture. In the north most were lived in until now, at the bottom of the map hardly one.
static func age(plot: Dictionary) -> String:
	var lost := clampf(float(plot.get("lost", 0.0)), 0.0, 1.0)
	var on := absi(hash("age %s" % plot.get("number", 0))) % 1000 / 1000.0
	if on < 0.9 - 1.4 * lost:
		return "lived"
	return "looted" if on < 1.15 - 0.85 * lost else "snowed"


## What lies in a cupboard: the same number gives the same things. `lost`: 0 in the north, 1 at the bottom of the map.
static func finds(lib, table: String, lost: float, number: int) -> Array:
	var all: Dictionary = lib.json_kept("data/finds")
	var dice := RandomNumberGenerator.new()
	dice.seed = number
	dice.randi()
	if dice.randf() < _between(all.empty, lost):
		return []
	var t: Dictionary = all.tables[table]
	var names: Array = t.things.keys().filter(func(k): return lib.json_kept("data/things").has(k) or lib.json_kept("data/weapons").has(k))
	var out := []
	for n in dice.randi_range(1, int(t.most)):
		var sum := 0.0
		for k in names:
			sum += _between(t.things[k], lost)
		var on := dice.randf() * sum
		for k in names:
			on -= _between(t.things[k], lost)
			if on <= 0.0:
				if not out.any(func(o): return o.thing == k):
					var count := 1
					if all.counts.has(k):
						var c: Array = all.counts[k]
						count = dice.randi_range(roundi(_between(c.map(func(v): return v[0]), lost)), roundi(_between(c.map(func(v): return v[1]), lost)))
					out.append({"thing": k, "count": count})
				break
	return out


static func _between(v: Array, lost: float) -> float:
	var x := clampf(lost, 0.0, 1.0) * (v.size() - 1)
	var i := mini(int(x), v.size() - 2)
	return lerpf(v[i], v[i + 1], x - i)


## A piece of a city as a scene: everything whose middle lies in `area`. `scene` has the rest (id, start, light ...).
static func cut(lib, land: Dictionary, area: Rect2, scene: Dictionary) -> Dictionary:
	var s: Dictionary = scene.duplicate(true)
	s.size = [area.position.x, area.position.y, area.end.x, area.end.y]
	for l in LISTS + ["ground", "infected", "lights", "things"]:
		if not s.has(l):
			s[l] = []
	s.ground.append_array(ground(land, area))
	for p in land.plots:
		if area.has_point(Vector2(p.at[0], p.at[1])) and area.encloses(rect_of(lib.json_kept("data/plans")[p.plan], p)):
			var h := house(lib, p)
			for l in LISTS:
				s[l].append_array(h[l])
			s.lights.append_array(h.get("lights", []))
	for f in land.fences:
		if area.has_point(Vector2(f.from[0], f.from[1])) and area.has_point(Vector2(f.to[0], f.to[1])):
			s.walls.append(fence(f))
	for p in land.props:
		if area.has_point(Vector2(p.at[0], p.at[1])):
			s.props.append(p.duplicate())
	for p in told(lib, land):
		if area.has_point(Vector2(p.at[0], p.at[1])):
			s.props.append(p.duplicate())
	if land.get("id", "") == "country":
		for p in lib.json_kept("data/tales").get("signs", []):
			if area.has_point(Vector2(p.at[0], p.at[1])):
				s.spots.append({"id": "tale_" + p.id, "kind": "read", "at": p.at, "label": p.label, "seconds": 1, "holds": [], "for_each_two": false, "reads": p.reads})
	return s


## Streets as plates. `of` is the whole street that a piece belongs to, so that ruts go on from piece to piece. One that runs at
## an angle has `slant`, and its rectangles are as if it ran from north to south.
static func ground(land: Dictionary, area: Rect2) -> Array:
	var out := [{"kind": "grass", "rect": _list(area), "up": 0.0}]
	for g in land.get("ground", []):		# a rink, a square
		var r := Rect2(g.rect[0], g.rect[1], g.rect[2], g.rect[3])
		if r.intersects(area):
			out.append({"kind": g.kind, "rect": _list(r.intersection(area)), "of": _list(r), "up": 0.006})
	for t in land.streets:
		var a := Vector2(t.from[0], t.from[1])
		var b := Vector2(t.to[0], t.to[1])
		var w := float(t.width)
		var great: float = 0.004 if t.kind == "main" else 0.0
		if not Rect2(a, Vector2.ZERO).expand(b).grow(w).intersects(area):
			continue
		if absf(a.x - b.x) < 0.05 or absf(a.y - b.y) < 0.05:
			var r := Rect2(a, Vector2.ZERO).expand(b).grow(w * 0.5)
			if t.kind != "lane" and r.grow(2.0).intersects(area):
				out.append({"kind": "pavement", "rect": _list(r.grow(2.0).intersection(area)), "of": _list(r.grow(2.0)), "up": 0.008})
			if r.intersects(area):
				out.append({"kind": "road", "rect": _list(r.intersection(area)), "of": _list(r), "up": 0.012 + great + (0.002 if a.x == b.x else 0.0)})
			continue
		var l := a.distance_to(b) + w * 0.7
		var m := (a + b) * 0.5
		var angle := -atan2(b.x - a.x, b.y - a.y)
		var n := ceili(l / 24.0)
		for walk in [2.0, 0.0]:
			var of := Rect2(m - Vector2(w * 0.5 + walk, l * 0.5), Vector2(w + walk * 2.0, l))
			for i in n:
				var piece := Rect2(of.position + Vector2(0, l * i / n), Vector2(of.size.x, l / n))
				if area.has_point(m + (piece.get_center() - m).rotated(angle)):
					out.append({"kind": "pavement" if walk > 0.0 else "road", "rect": _list(piece), "of": _list(of), "slant": angle, "up": 0.009 if walk > 0.0 else 0.017})
	return out


## What of a city lies in which of its blocks: {block: {"plots", "fences", "props"}}. `more`: props besides, `told` for the country.
static func by_block(land: Dictionary, more := []) -> Dictionary:
	var out := {}
	var rects := []
	for b in land.blocks:
		out[b.id] = {"rect": Rect2(b.rect[0], b.rect[1], b.rect[2], b.rect[3]), "plots": [], "fences": [], "props": []}
		rects.append([out[b.id].rect, out[b.id]])
	for l in ["plots", "fences", "props"]:
		for e in land[l] + (more if l == "props" else []):
			var at: Vector2 = Vector2(e.at[0], e.at[1]) if e.has("at") else Vector2(e.from[0], e.from[1])
			for r in rects:
				if r[0].has_point(at):
					r[1][l].append(e)
					break
	return out


## What dev/make_tales.py has put out of doors. Whoever shows a block has to ask for it, or one bumps into things that nobody sees.
static func told(lib, land: Dictionary) -> Array:
	return lib.json_kept("data/tales").get("props", []) if land.get("id", "") == "country" else []


static func fence(f: Dictionary) -> Dictionary:
	return {"from": f.from.duplicate(), "to": f.to.duplicate(), "height": 1.7, "kind": "fence", "hides": true, "stops": false}


static func _place(p: Array, at: Vector2, q: int, m: bool) -> Array:
	var v := at + turned(Vector2(p[0], p[1]), q, m)
	return [snappedf(v.x, 0.001), snappedf(v.y, 0.001)]


static func _line(x: Dictionary, at: Vector2, q: int, m: bool) -> Dictionary:
	var out: Dictionary = x.duplicate()
	var a := _place(x.from, at, q, m)
	var b := _place(x.to, at, q, m)
	# always from west to east and from north to south, as in every other scene
	var back: bool = a[0] > b[0] + 0.001 or a[1] > b[1] + 0.001
	out.from = b if back else a
	out.to = a if back else b
	return out


static func _rect(r: Array, at: Vector2, q: int, m: bool) -> Array:
	var a := turned(Vector2(r[0], r[1]), q, m)
	var b := turned(Vector2(r[0] + r[2], r[1] + r[3]), q, m)
	return _list(Rect2(at + a, Vector2.ZERO).expand(at + b))


static func _list(r: Rect2) -> Array:
	return [snappedf(r.position.x, 0.001), snappedf(r.position.y, 0.001), snappedf(r.size.x, 0.001), snappedf(r.size.y, 0.001)]
