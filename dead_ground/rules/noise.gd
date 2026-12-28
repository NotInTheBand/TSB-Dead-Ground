extends RefCounted
## Whoever makes a noise tells everybody who can hear it, and nobody exactly where.


## `loud` is how far it can just be heard in the open. `wakes`: whether the infected care.
static func make(w, what: String, at: Vector2, loud: float, by := "", tell_players := true) -> void:
	if loud <= 0.0:
		return
	if w.s.heroes.has(by):
		# their own, for the ring that shows how far it went
		w.tell(by, {"kind": "own", "what": what, "at": w.plain(at), "far": snappedf(loud, 0.1)})
	var inside: String = w.body.is_inside(at)
	for i in w.s.infected.values():
		if i.state == "dead" or i.id == by or at.distance_squared_to(i.at) > loud * loud:
			continue
		var far: float = _far(w, at, inside, i.at, i.inside) / (i.ears * w.lv("ears"))
		if far < loud:
			w.infected.hear(w, i, at, far, loud, by)
	if tell_players:
		for h in w.s.heroes.values():
			if h.id == by or h.state == "dead" or at.distance_to(h.at) > loud * 1.3:
				continue
			_player_hears(w, h, what, at, inside, loud, by)
	for g in w.guests:
		if g.has_method("hear"):
			g.hear(w, what, at, loud, by)


## A noise that only people care about, such as the infected's own.
static func only_players(w, what: String, at: Vector2, loud: float, by := "") -> void:
	var inside: String = w.body.is_inside(at)
	for h in w.s.heroes.values():
		if h.state != "dead" and at.distance_to(h.at) < loud:
			_player_hears(w, h, what, at, inside, loud, by)


static func _player_hears(w, h: Dictionary, what: String, at: Vector2, inside: String, loud: float, by: String) -> void:
	var far: float = _far(w, at, inside, h.at, w.body.is_inside(h.at)) / w.numbers.hearing.player_ears
	if far >= loud:
		return
	var g := guess(w, h, at, loud)
	if w.s.heroes.has(by):
		if g.off > 0.0:
			h.heard[by] = {"at": g.at, "off": g.off, "time": w.time}
		else:
			# in sight: the memory keeps that place, nobody has to hear it
			h.heard.erase(by)
			if what == "step":
				return
	w.tell(h.id, {"kind": "noise", "what": what, "at": w.plain(g.at), "off": snappedf(g.off, 0.1), "loud": snappedf(clampf(1.0 - far / loud, 0.05, 1.0), 0.01)})


## Where somebody believes that it came from. Exact only for whoever sees the place.
static func guess(w, h: Dictionary, at: Vector2, loud: float) -> Dictionary:
	if w.sight.is_in_sight(w, h, at):
		return {"at": at, "off": 0.0}
	var n: Dictionary = w.numbers.hearing
	var off := clampf(n.player_off_min + h.at.distance_to(at) * 0.12, n.player_off_min, n.player_off_max)
	return {"at": at + Vector2.from_angle(w.rng.randf() * TAU) * off * sqrt(w.rng.randf()), "off": off}


static func _far(w, a: Vector2, in_a: String, b: Vector2, in_b: String) -> float:
	var n: Dictionary = w.numbers.hearing
	var far := a.distance_to(b)
	if not w.body.sees(a, b):
		far *= n.behind_wall
	if in_a != in_b:
		far += n.other_house
	return far
