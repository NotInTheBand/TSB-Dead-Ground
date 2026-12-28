extends RefCounted
## People who come up the road to a post that still stands, on foot and in cars, first a few, then too many. Players decide at
## the gap in the wire: open, and they come in; shut, and they stand before it, plead, and in the end go round the long way.
## Neither is right. Whoever has been bitten says that it is nothing, limps, and falls inside. One can see and hear that before.

const NEAR := 3.5

var w
var people  ## people.gd
var d := {}  ## the part `refugees` of a scene: {from, gate, before, inside, round, every, most, all, begins, bitten: which one of them, waits}
## who: id -> {is: "comes" | "waits" | "round" | "in" | "lost", since}
var m := {"made": 0, "next": 0.0, "open": true, "who": {}, "in": 0, "round": 0, "lost": 0, "falls": []}


func setup(world, civilians, data: Dictionary, saved := {}) -> void:
	w = world
	people = civilians
	d = data
	if not saved.is_empty():
		m = saved


func offers(hero: String) -> Array:
	if not w.is_up(hero) or w.at(hero).distance_to(w.place(d.gate)) > NEAR:
		return []
	return [{"do": "shut"} if m.open else {"do": "open"}]


func wish(hero: String, what: Dictionary) -> bool:
	if what.get("do") not in offers(hero).map(func(o): return o.do):
		return false
	m.open = what.do == "open"
	w.tell("gap", {"open": m.open, "by": hero})
	return true


## Somebody who is here already, such as whoever left their car on the road.
func adopt(id: String) -> void:
	if people.m.has(id) and not m.who.has(id):
		m.who[id] = {"is": "comes", "since": w.time}
		people.m[id].knows = true
		people.send(id, d.inside if m.open else d.before)


func tick(dt: float) -> void:
	m.next -= dt
	if m.next <= 0.0 and w.time >= float(d.get("begins", 0.0)) and m.made < int(d.all) and _waiting() < int(d.most):
		m.made += 1
		# Closer and closer behind each other.
		m.next = lerpf(d.every[0], d.every[1], float(m.made) / d.all) * (0.7 + 0.6 * w.roll())
		var id := "refugee_%d" % m.made
		people.add(id)
		w.gets_out(id, w.nearest_free(w.place(d.from) + Vector2(w.roll() * 5.0, w.roll() * 5.0)))
		adopt(id)
		if float(m.made) in d.get("bitten", []):  # numbers out of a file are never whole ones
			people.m[id].bitten = true
			people.m[id].falls_at = w.time + float(d.get("falls_after", 100.0))
			people.m[id].hides_it = true
	for id in m.who:
		var now: Dictionary = m.who[id]
		if now.is not in ["comes", "waits", "round"]:
			continue
		if people.m[id].does == "gone" and people.m[id].get("sent", "") in [d.inside, d.round]:
			now.is = "in" if people.m[id].sent == d.inside else "round"
			m[now.is] += 1
			if people.m[id].bitten and now.is == "in":
				m.falls.append({"who": id, "at": maxf(people.m[id].falls_at, w.time + 5.0)})
			now.is = "done"
			continue
		if people.m[id].does in ["dead", "gone"]:
			now.is = "lost"
			m.lost += 1
			continue
		match now.is:
			"comes":
				people.m[id].fear = maxf(people.m[id].fear, people.d.afraid + 2.0)
				if not m.open and people.m[id].sent == d.inside:
					people.send(id, d.before)
				elif m.open and people.m[id].sent == d.before:
					people.send(id, d.inside)
				if not m.open and w.at(id).distance_to(w.place(d.before)) < 6.0:
					now.is = "waits"
					now.since = w.time
					w.tell("pleads", {"who": id})
			"waits":
				people.m[id].fear = maxf(people.m[id].fear, people.d.afraid + 2.0)
				if m.open:
					now.is = "comes"
				elif w.time - now.since > float(d.waits) or not w.foes_near(w.at(id), 18.0).is_empty():
					now.is = "round"
					people.send(id, d.round)
			"round":
				people.m[id].fear = maxf(people.m[id].fear, people.d.afraid + 2.0)
	for one in m.falls.duplicate():
		if w.time >= one.at:
			m.falls.erase(one)
			w.tell("stands_up_inside", {"who": one.who, "at": d.inside})


func _waiting() -> int:
	return m.who.values().filter(func(one): return one.is in ["comes", "waits"]).size()


## ---- Saving in the middle

## Everything to remember, as plain data.
func save() -> Dictionary:
	return {"m": m}.duplicate(true)


## Goes on from there, after `setup`. False, and nothing changed, if it makes no sense.
func load(data: Dictionary) -> bool:
	var all := data.duplicate(true)
	m = all.m
	return true
