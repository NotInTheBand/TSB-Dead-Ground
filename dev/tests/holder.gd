extends "res://dev/tests/bot.gd"
## A test player who holds Echo: carries boxes, shuts the frames, stands at a side, fetches rounds, goes where the wire is beaten,
## and, as "runner", goes out in the pause and stops the horn. "idle" stands at the stove and only hits what is beside him.

const SIDES := {"gate": Vector2(-26.5, -2), "corner": Vector2(-24, -13), "wire": Vector2(-24, 10.5)}
const BOXES := {"gate": Vector2(-27.5, -4), "corner": Vector2(-24.5, -12.7), "wire": Vector2(-24, 12)}

var side := "gate"
var alarm_at := -99.0
var given := []
var origin := Vector2.ZERO   # where Echo's stove lies in the scene
var began := 0.0             # and when its evening began, by view().time


func think(w) -> void:
	super.think(w)
	var h: Dictionary = w.s.heroes[id]
	if w.light.is_night(w) and w.s.dark.has("echo") != h.torch and w.turn % 20 == 0 and h.state == "up":
		var n := _in_bag(w.view(id).me, "torch")
		if n >= 0:
			w.wish(id, {"do": "pocket", "n": n})


func _errands_from(_at: Vector2) -> Array:
	return []


func _defend(w, v: Dictionary, me: Dictionary, at: Vector2, close: Array) -> bool:
	at -= origin
	if heard != null and v.time - heard.time < 0.6 and habit != "idle":
		for s in SIDES:
			if (heard.at - origin).distance_to(SIDES[s]) < 9.0 and v.time > alarm_at + 8.0:
				side = s
				alarm_at = v.time
	if close.is_empty():
		return false
	var least: float = close[0][0]
	var target: String = close[0][1]
	var gun := _gun(me)
	var has: bool = gun != "" and _rounds(me) > 0
	if least < 2.6 and (not has or least < 1.8):
		_blade(w, me)
		w.wish(id, {"do": "attack", "target": target})
		return true
	if habit == "idle":
		return true
	if close.filter(func(c): return c[0] < 6.0).size() >= 3 and v.time > fled + 4.0:
		fled = v.time
		var to = [Vector2(0, 3), Vector2(8, -8), Vector2(8, 10), Vector2(-14, 8), Vector2(20, 4)].filter(func(p): return at.distance_to(p) > 9.0 and not _between(close, at + origin, p + origin)).pop_front()
		w.wish(id, {"do": "go", "at": _out(to if to != null else Vector2(20, 4)), "run": true})
		return true
	if v.time < fled + 2.0:
		return true
	if habit == "runner" and w.s.defence.horn and w.s.flags.has("quiet") and least > 5.0 and _rounds(me) > 6:
		return false
	if has and least < 17.0:
		if me.weapon.id != gun:
			w.wish(id, {"do": "swap"})
		w.wish(id, {"do": "attack", "target": target})
		return true
	return least < 5.0 and not has


func _rounds(me: Dictionary) -> int:
	var n := 0
	for g in [me.weapon, me.other]:
		if g != null and g.id.begins_with("pistol"):
			n += int(g.rounds)
	for b in me.bag:
		if b != null and b.get("thing", "") == "pistol_rounds":
			n += int(b.count)
	return n


func _errand(w, v: Dictionary, me: Dictionary, at: Vector2) -> void:
	at -= origin
	if habit == "idle":
		return
	var hand = v.at_hand
	var hows: Array = [] if hand == null else hand.verbs.map(func(x): return x.how)
	if v.time - began < 112.0:
		if _gun(me) == "" and v.time - began > 8.0:
			if hand != null and hand.target == "arms_table":
				w.wish(id, {"do": "use", "target": "arms_table"})
			else:
				_echo_to(w, Vector2(-9.6, 2.2), at)
			return
		if me.get("hands") == "rounds":
			var to: String = ["gate", "corner", "wire"].filter(func(s): return not s in given).pop_front()
			if "leave " + to in hows:
				w.wish(id, {"do": "use", "target": hand.target, "how": "leave " + to})
				given.append(to)
			else:
				_echo_to(w, BOXES[to], at)
			return
		if given.size() < 3:
			if "box" in hows:
				w.wish(id, {"do": "use", "target": hand.target, "how": "box"})
			else:
				_echo_to(w, Vector2(0, 8), at)
			return
	if v.time - began > 95.0 and not (habit == "runner" and w.s.defence.horn and w.s.flags.has("quiet")) and not w.s.doors.gate_town.broken and w.s.doors.gate_town.open and id == "p1":
		if at.distance_to(Vector2(-31, -3)) > 1.5:
			_echo_to(w, Vector2(-30.8, -3), at)
		else:
			w.wish(id, {"do": "use", "target": "gate_town", "how": "close"})
		return
	if habit == "runner" and w.s.defence.horn and w.s.flags.has("quiet") and _rounds(me) > 6:
		if "horn" in hows:
			w.wish(id, {"do": "use", "target": hand.target, "how": "horn"})
			return
		if at.x > -32.5 and not w.s.doors.gate_town.open:
			w.wish(id, {"do": "use", "target": "gate_town", "how": "open"}) if at.distance_to(Vector2(-31, -3)) < 1.6 else _echo_to(w, Vector2(-30.8, -3), at)
			return
		_echo_to(w, Vector2(-52.6, -4.6), at)
		return
	if _rounds(me) < 9:
		for s in [side, "gate", "corner", "wire"]:
			if w.s.defence.sides[s].left > 0:
				if "rounds " + s in hows:
					w.wish(id, {"do": "use", "target": hand.target, "how": "rounds " + s})
				else:
					_echo_to(w, BOXES[s], at)
				return
	if at.distance_to(SIDES[side]) > 3.0:
		_echo_to(w, SIDES[side], at)
	else:
		w.wish(id, {"do": "look", "at": _out(at + (SIDES[side] - Vector2(0, 0)).normalized().rotated(rng.randf_range(-0.8, 0.8)) * 8.0)})


## A place in Echo's own metres, as the scene has it.
func _out(to: Vector2) -> Array:
	return _a(to + origin)


func _echo_to(w, to: Vector2, at: Vector2) -> void:
	_to(w, to + origin, at + origin)


func _to(w, to: Vector2, at: Vector2) -> void:
	w.wish(id, {"do": "stance", "to": "walk"})
	if at.distance_to(to) > 6.0:
		w.wish(id, {"do": "look", "at": _a(to)})
	w.wish(id, {"do": "go", "at": _a(to), "run": at.distance_to(to) > 8.0})
