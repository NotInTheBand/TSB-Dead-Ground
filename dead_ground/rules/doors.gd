extends RefCounted
## Doors, gates, the bar and the chair under a handle. Shut ones hold the infected up, until they break.
## `strength` in the scene: seconds of beating it stands, `swings`: [seconds to open, to shut]. Kind "wire" is never opened by hand, only broken.


static func setup(w) -> void:
	w.s.doors = {}
	for e in w.scene.get("doors", []):
		w.s.doors[e.id] = fresh(w, e)
		w.body.door(e.id, e.get("open", false))


## A door as nobody has touched it yet.
static func fresh(w, e: Dictionary) -> Dictionary:
	var a: Vector2 = w.from_plain(e.from)
	var b: Vector2 = w.from_plain(e.to)
	return {"open": e.get("open", false), "locked": e.get("locked", false), "barred": false, "broken": false, "key": e.get("key", ""),
		"bar": e.get("bar", false), "kind": e.get("kind", "door"), "label": e.get("label", "Door"), "from": a, "to": b, "at": (a + b) / 2.0,
		"wedged": e.get("kind", "") == "wedged", "harm": 0.0, "strength": float(e.get("strength", 0.0)), "swings": e.get("swings", []), "beat": 0.0, "noise": 0.0, "stays": e.get("stays", "")}


## A bar is only seen from the side where it lies.
static func as_seen(w, h: Dictionary, d: Dictionary) -> Dictionary:
	return {"open": d.open, "locked": d.locked, "broken": d.broken, "barred": d.barred and w.body.is_inside(h.at) != ""}


static func beside(w, id: String, from: Vector2) -> Vector2:
	var d: Dictionary = w.s.doors[id]
	return Geometry2D.get_closest_point_to_segment(from, d.from.lerp(d.to, 0.2), d.from.lerp(d.to, 0.8))


static func swing(w, id: String, open: bool, by: String, quiet := false) -> void:
	var d: Dictionary = w.s.doors[id]
	d.open = open
	if open:
		d.locked = false
		d.barred = false
		d.wedged = false
	w.body.door(id, open)
	w.light.forget(w)
	for h in w.s.heroes.values():
		if h.id == by:
			h.doors[id] = as_seen(w, h, d)
	if not quiet:
		w.noise.make(w, "door", d.at, w.numbers.loud.gate if d.kind == "gate" else w.numbers.loud.door, by)


## Whether somebody stands in it, so that it can't be shut.
static func is_blocked(w, id: String) -> bool:
	return _blocker(w, id) != ""


static func why_blocked(w, id: String, asks: String) -> String:
	var who := _blocker(w, id)
	return "You stand in it yourself. Step aside" if who == asks else "One of them lies or stands in it" if w.s.infected.has(who) else "Somebody stands in it"


static func _blocker(w, id: String) -> String:
	var d: Dictionary = w.s.doors[id]
	for part in [w.s.heroes, w.s.infected]:
		for o in part.values():
			if o.at.distance_to(Geometry2D.get_closest_point_to_segment(o.at, d.from, d.to)) < 0.55:
				return o.id
	return ""


## The shut door that somebody has to break to get there: the one with the least way round, in reach of both.
static func in_the_way(w, from: Vector2, to: Vector2) -> String:
	var best := ""
	var least := from.distance_to(to) + 26.0
	for id in w.s.doors:
		var d: Dictionary = w.s.doors[id]
		if d.open or d.stays != "":
			continue
		var far: float = from.distance_to(d.at) + d.at.distance_to(to)
		# where as many beat as have room, the next ones rather look for another
		if from.distance_to(d.at) >= 40.0 or far >= least:
			continue
		var there: int = w.near_infected(d.at, 6.0).filter(func(i): return i.state == "beat" and i.door == id and i.at.distance_to(from) > 0.1).size()
		if there >= int(w.numbers.doors.beaters_most) - 1:
			far += 8.0
		if far < least:
			var way: float = w.body.way(from, d.at.move_toward(from, 0.9))
			if way < INF:
				least = far
				best = id
	return best


static func strength(w, d: Dictionary) -> float:
	var n: Dictionary = w.numbers.doors
	if d.strength > 0.0:
		return d.strength
	return n.strength_bar if d.barred else (n.strength_locked if d.locked else n.strength)


static func beaten(w, id: String, dt: float) -> void:
	w.s.doors[id].beat += dt


static func tick(w, dt: float) -> void:
	for id in w.s.doors:
		var d: Dictionary = w.s.doors[id]
		if d.open:
			continue
		d.noise -= dt
		if d.beat <= 0.0:
			continue
		# many beat harder, but only so many fit before a door
		var most: float = w.numbers.doors.beaters_most * dt * w.numbers.doors.beat_each_second
		var now := minf(d.beat, most)
		d.beat = minf(d.beat - now, 0.3 * w.numbers.doors.beaters_most)
		d.harm += now
		if d.noise <= 0.0:
			d.noise = 1.6
			w.noise.make(w, "beat", d.at, w.numbers.loud.beat, "door")
		if d.harm >= strength(w, d):
			fall(w, id)


## Nobody shuts it any more.
static func fall(w, id: String) -> void:
	var d: Dictionary = w.s.doors[id]
	d.broken = true
	swing(w, id, true, "", true)
	w.noise.make(w, "break", d.at, w.numbers.loud["break"], "door")
	w.tell_who_sees(d.at, {"kind": "break", "what": id, "at": w.plain(d.at)})
