extends RefCounted
## Hundreds of infected in the streets of a city: the second ring (docs/BODY.md, "A crowd"). They walk up and down along lines, without a body
## and without looking for a way, so they cost next to nothing. Whoever comes near a player, hears something loud or is hit becomes one of
## `w.s.infected` in the same tick, as the one they were: same name, clothes, health, place. Left alone and out of sight they go back.
## A scene says where:
##   "crowd": [{"id": "lenin_street", "along": [[x, z], ...], "wide": 6, "count": 40, "lost": 0.5}]
## `wide`: metres of street in which they walk. `lost`: how long ago the place fell, 0 to 1. It decides who they are (data/crowd.json, "ages").
## The oldest go in herds: one wakes, all wake.
## With `roam` in the scene others are on their way over the whole land: rules/roam.gd says where, here they walk like everybody else.

const KIND := "crowd"
const EVERY := 5             # ticks between two steps
const SQUARE := 16.0         # metres of the net
const ROUGH := 40            # the same for those far from everybody

var d := {}
var lines := []              # [{"id", "points", "wide", "age"}]
var roam = null              # rules/roam.gd, if the scene has some who roam
var _w
var _net := {}               # square -> {name: true}
var _net_of = null           # the state it belongs to
var _turns := []             # ROUGH times {name: true}: who has their turn in which tick. By the name, so that it is the same after a save
var _close := []             # EVERY times the same, only those who aren't far


func setup(w) -> void:
	_w = w
	d = w.lib.json("data/crowd")
	for e in w.scene.crowd:
		lines.append({"id": e.id, "points": e.along.map(func(p): return w.from_plain(p)), "wide": float(e.get("wide", 6.0)), "age": _age(float(e.get("lost", 0.0)))})
	w.s.crowd = {"on": {}, "back": {}, "waits": []}
	for k in lines.size():
		_fill(k, int(w.scene.crowd[k].get("count", 0)), str(w.scene.crowd[k].id))
	if w.scene.has("roam"):
		roam = w.lib.of("rules/roam").new()
		roam.setup(w, self)
	w.saved.crowd = w.s.crowd.duplicate(true)      # the world made its first copy before we were there
	w.guests.append(self)


func close() -> void:
	_w.guests.erase(self)
	_net_of = null
	roam = null
	_w = null


func _age(lost: float) -> int:
	for k in d.ages.size():
		if lost <= d.ages[k].upto:
			return k
	return d.ages.size() - 1


func _fill(k: int, count: int, name: String) -> void:
	var line: Dictionary = lines[k]
	var age: Dictionary = d.ages[line.age]
	var legs: int = line.points.size() - 1
	var n := 0
	while n < count:
		var many: int = mini(count - n, _w.rng.randi_range(int(age.herd[0]), int(age.herd[1])) if age.has("herd") else 1)
		if age.has("herd") and count - n - many < 4:
			many = count - n              # nobody of these goes alone
		var herd := "%s_%d" % [name, n] if many > 1 else ""
		var leg: int = _w.rng.randi() % legs
		var share: float = _w.rng.randf()
		var on := 1 if _w.rng.randf() < 0.5 else -1
		var pace: float = _w.rng.randf_range(age.pace[0], age.pace[1])
		for j in many:
			var id := "%s_%d" % [name, n]
			var off: float = _w.rng.randf_range(-0.5, 0.5) * line.wide
			var a: Vector2 = line.points[leg]
			var b: Vector2 = line.points[leg + 1]
			var way := (b - a).normalized()
			var at: Vector2 = a.lerp(b, share) + way.orthogonal() * off + (way * _w.rng.randf_range(-4.0, 4.0) if many > 1 else Vector2.ZERO)
			_w.s.crowd.on[id] = {"at": at, "facing": (way * on).angle(), "line": k, "to": leg + 1 if on > 0 else leg, "on": on, "off": off, "pace": pace * (1.0 if many == 1 else _w.rng.randf_range(0.95, 1.05)),
				"kind": _kind(age), "look": {"clothes": age.clothes[_w.rng.randi() % age.clothes.size()]}, "health": -1.0, "herd": herd, "until": 0.0, "far": false}
			n += 1


func _kind(age: Dictionary) -> String:
	var x: float = _w.rng.randf()
	for kind in age.kinds:
		x -= age.kinds[kind]
		if x <= 0.0:
			return kind
	return age.kinds.keys()[0]


# --- Walking ---------------------------------------------------------------------------------------

func tick(w, _dt: float) -> void:
	var s: Dictionary = w.s.crowd
	_walk(w, s)
	if w.turn % EVERY == 0:
		_who_comes_near(w, s)
	if w.turn % 20 == 7:
		_back(w, s)
	if roam != null and w.turn % 20 == 13:
		roam.tick(w, 1.0)
	for k in d.in_a_tick:
		if s.waits.is_empty():
			break
		var one: Dictionary = s.waits.pop_front()
		if wake(one.id) and one.has("at"):
			w.infected.hear(w, w.s.infected[one.id], one.at, one.far, one.loud, one.by)


## A share of them in each tick: whoever is near a player every EVERY ticks, the others every ROUGH ticks.
func _walk(w, s: Dictionary) -> void:
	_find_all()
	var there: Array = w.s.heroes.values().map(func(h): return h.at)
	var rough2: float = d.rough_from * d.rough_from
	var now: int = w.turn % ROUGH
	var close: Dictionary = _close[now % EVERY]
	var who: Array = close.keys()
	for id in _turns[now]:
		if not close.has(id):
			who.append(id)
	who.sort()
	for id in who:
		var i = s.on.get(id)
		if i == null:
			continue
		var was: bool = i.far
		i.far = true
		for at in there:
			if i.at.distance_squared_to(at) < rough2:
				i.far = false
		if i.far:
			close.erase(id)
		else:
			close[id] = true
		if i.until > w.time:
			continue
		var line: Dictionary = lines[i.line] if i.line >= 0 else {}
		var goal: Vector2 = _goal(line, i) if i.line >= 0 else roam.place(i)
		var step: float = i.pace * 0.05 * (ROUGH if was else EVERY)
		if i.line < 0:
			step *= roam.CATCHES_UP
			if goal.distance_to(i.at) > roam.LEFT_BEHIND:
				if not i.far:
					i.until = w.time + 5.0       # not straight through the houses where somebody may look
					continue
				step = INF
		var way: Vector2 = goal - i.at
		var from: Vector2 = i.at
		if way.length() <= step:
			if i.line < 0 and goal.distance_to(i.at) > 0.05:
				i.facing = way.angle()
			i.at = goal
			if i.line < 0:
				pass
			elif i.to + i.on < 0 or i.to + i.on >= line.points.size():
				i.on = -i.on
			i.to += i.on if i.line >= 0 else 0
		else:
			i.at += way.normalized() * step
			i.facing = way.angle()
		var a := Vector2i((from / SQUARE).floor())
		var b := Vector2i((i.at / SQUARE).floor())
		if a != b:
			_net[a].erase(id)
			_into(b, id)
		if i.herd == "" and w.rng.randf() < d.stops * (ROUGH / float(EVERY) if was else 1.0):
			i.until = w.time + w.rng.randf_range(d.stop_for[0], d.stop_for[1])


## The point of the line that somebody walks to, on their own side of the street.
func _goal(line: Dictionary, i: Dictionary) -> Vector2:
	var to: Vector2 = line.points[i.to]
	var from: Vector2 = line.points[i.to - 1] if i.to > 0 else line.points[1]
	var way := (to - from).normalized() * (1.0 if i.to > 0 else -1.0)
	return to + way.orthogonal() * i.off


func _into(square: Vector2i, id: String) -> void:
	if not _net.has(square):
		_net[square] = {}
	_net[square][id] = true
	_turns[id.hash() % ROUGH][id] = true
	if not _net_of.on[id].far:
		_close[id.hash() % EVERY][id] = true


func _is_gone(id: String, at: Vector2) -> void:
	_net[Vector2i((at / SQUARE).floor())].erase(id)
	_turns[id.hash() % ROUGH].erase(id)
	_close[id.hash() % EVERY].erase(id)


## The net is only thrown out anew for another state. Otherwise whoever walks into another square is moved.
func _find_all() -> void:
	if is_same(_net_of, _w.s.crowd):
		return
	_net = {}
	_close = range(EVERY).map(func(_k): return {})
	_turns = range(ROUGH).map(func(_k): return {})
	_net_of = _w.s.crowd
	for id in _net_of.on:
		_into(Vector2i((_net_of.on[id].at / SQUARE).floor()), id)


## The names of those within `far` metres and some more, always in the same order.
func _near(at: Vector2, far: float) -> Array:
	_find_all()
	var out := []
	var a := Vector2i(((at - Vector2(far, far)) / SQUARE).floor())
	var b := Vector2i(((at + Vector2(far, far)) / SQUARE).floor())
	for x in range(a.x, b.x + 1):
		for z in range(a.y, b.y + 1):
			var some = _net.get(Vector2i(x, z))
			if some != null:
				out.append_array(some.keys())
	out.sort()
	return out


# --- From one ring into the other --------------------------------------------------------------------

## One of `w.s.infected` again. False if there is nobody of that name in the crowd.
func wake(id: String) -> bool:
	var s: Dictionary = _w.s.crowd
	var c = s.on.get(id)
	if c == null:
		return false
	_find_all()
	_is_gone(id, c.at)
	s.on.erase(id)
	var at: Vector2 = _w.body.nearest(c.at, c.at) if _w.body.has_method("nearest") else c.at
	var i: Dictionary = _w.infected.add(_w, {"id": id, "kind": c.kind, "at": at, "facing": c.facing, "look": c.look})
	if c.health > 0.0:
		i.health = c.health
	s.back[id] = {"line": c.line, "to": c.to, "on": c.on, "off": c.off, "pace": c.pace, "herd": c.herd, "goes": 0.0, "woke": false}
	if c.line < 0:
		s.back[id]["along"] = c.along
	return true


func _who_comes_near(w, s: Dictionary) -> void:
	var found := {}
	for h in w.s.heroes.values():
		for id in _near(h.at, d.wakes):
			var far: float = s.on[id].at.distance_to(h.at)
			if far < d.wakes:
				found[id] = minf(far, found.get(id, INF))
	# whoever else they go after, by squares: a house full of people asks once
	var at_risk := {}
	for g in w.guests:
		if g.has_method("prey"):
			for p in g.prey(w):
				var square := Vector2i((p.at / SQUARE).floor())
				if not at_risk.has(square):
					at_risk[square] = []
				at_risk[square].append(p.at)
	var reach := ceili(d.for_others / SQUARE)
	for square in at_risk:
		for x in range(square.x - reach, square.x + reach + 1):
			for z in range(square.y - reach, square.y + reach + 1):
				for id in _net.get(Vector2i(x, z), {}):
					for at in at_risk[square]:
						var far: float = s.on[id].at.distance_to(at)
						if far < d.for_others:
							found[id] = minf(far + d.wakes, found.get(id, INF))
	for id in _by_distance(found):
		_waits(s, {"id": id})
	for id in s.back:
		var b: Dictionary = s.back[id]
		var i = w.s.infected.get(id)
		if i == null:
			continue
		if b.herd != "" and not b.woke and w.infected.is_awake(i):
			_all_of(w, s, b, i)
		elif i.state == "idle" and w.time >= b.goes:
			_strolls(w, b, i)


func _by_distance(found: Dictionary) -> Array:
	var ids := found.keys()
	ids.sort_custom(func(a, b): return found[a] < found[b] or found[a] == found[b] and a < b)
	return ids


func _waits(s: Dictionary, one: Dictionary) -> void:
	if s.waits.size() < d.most_waiting and not s.waits.any(func(o): return o.id == one.id):
		s.waits.append(one)


## One of a herd has noticed something: so have all.
func _all_of(w, s: Dictionary, b: Dictionary, first: Dictionary) -> void:
	for id in s.back:
		if s.back[id].herd == b.herd:
			s.back[id].woke = true
			var i = w.s.infected.get(id)
			if i != null and i.state == "idle":
				w.infected.send(w, id, first.place if first.state != "hunt" else first.last)
	for id in s.on.keys():
		if s.on[id].herd == b.herd and s.on[id].at.distance_to(first.at) < d.herd_reach and wake(id):
			s.back[id].woke = true
			w.infected.send(w, id, first.place if first.state != "hunt" else first.last)


## Awake enough to have a body, but nobody woke them: they go on as before.
func _strolls(w, b: Dictionary, i: Dictionary) -> void:
	b.goes = w.time + d.strolls * w.rng.randf_range(0.7, 1.3)
	var goal: Vector2 = _goal(lines[b.line], b) if b.line >= 0 else roam.place(b)
	if b.line < 0:
		if i.at.distance_to(goal) < 1.5 or i.at.distance_to(goal) > roam.LEFT_BEHIND:
			return
	elif i.at.distance_to(goal) < 2.0:
		if b.to + b.on < 0 or b.to + b.on >= lines[b.line].points.size():
			b.on = -b.on
		b.to += b.on
		goal = _goal(lines[b.line], b)
	w.body.go(i.id, w.body.nearest(i.at, i.at.move_toward(goal, b.pace * d.strolls)), b.pace)
	w.act(i.id, "wander", d.strolls)
	i.home = i.at


func _back(w, s: Dictionary) -> void:
	for id in s.back.keys():
		var i = w.s.infected.get(id)
		if i == null or i.state == "dead":
			s.back.erase(id)
			continue
		if i.state != "idle" or i.reel > 0.0 or w.s.heroes.values().any(func(h): return h.at.distance_to(i.at) < d.rests or h.seen.has(id)):
			continue
		settle(id)


## Without a body again, whatever they were at. False if they are dead or were never one of the crowd. For places that fall asleep, too.
func settle(id: String) -> bool:
	var s: Dictionary = _w.s.crowd
	var i = _w.s.infected.get(id)
	if not s.back.has(id) or i == null or i.state == "dead":
		return false
	var b: Dictionary = s.back[id]
	s.back.erase(id)
	s.on[id] = {"at": i.at, "facing": i.facing, "line": b.line, "to": b.to, "on": b.on, "off": b.off, "pace": b.pace, "kind": i.kind, "look": i.look, "health": i.health, "herd": b.herd, "until": 0.0, "far": false}
	if b.line < 0:
		s.on[id]["along"] = b.along
		if not s.roams.has(b.herd):
			roam.leave(s.on[id])
	_w.body.take(id)
	_w.s.infected.erase(id)
	_w._acts.erase(id)
	_find_all()
	_into(Vector2i((i.at / SQUARE).floor()), id)
	return true


# --- What others ask ------------------------------------------------------------------------------------

func hear(w, _what: String, at: Vector2, loud: float, by: String) -> void:
	var s: Dictionary = w.s.crowd
	if s.on.is_empty() or by != "" and (w.s.infected.has(by)):
		return
	if roam != null:
		roam.hear(w, at, loud)
	var found := {}
	var ears: float = w.lv("ears")
	for id in _near(at, loud):
		var far: float = s.on[id].at.distance_to(at) / ears
		if far < loud:
			found[id] = far
	var room: int = int(w.lv("awake")) * w.players.size()       # no more than may wake at all
	for id in _by_distance(found).slice(0, room):
		_waits(s, {"id": id, "at": at, "far": found[id], "loud": loud, "by": by})


## Who of them may be seen within so many metres, for sight.gd: quicker than asking for every single one.
func near(at: Vector2, far: float) -> Array:
	return _near(at, far).map(func(id): return {"id": id, "at": _w.s.crowd.on[id].at})


func shown(w, id: String) -> Dictionary:
	var c = w.s.crowd.on.get(id)
	if c == null:
		return {}
	return {"kind": "infected", "look": c.look, "at": w.plain(c.at), "facing": snappedf(c.facing, 0.01), "act": "stand" if c.until > w.time else "wander", "state": "stand", "type": c.kind}


func save() -> Dictionary:
	return {}


func load(_from: Dictionary, _whole: bool) -> void:
	_net_of = null
	if roam != null:
		roam.take_up()


# --- A saved state --------------------------------------------------------------------------------------

## What is wrong with a saved crowd, or "".
func unfit(_from: Dictionary, state: Dictionary) -> String:
	var s = state.get("crowd")
	if not s is Dictionary or not s.get("on") is Dictionary or not s.get("back") is Dictionary or not s.get("waits") is Array:
		return "no crowd"
	if s.on.size() > 5000 or s.back.size() > 1500 or s.waits.size() > d.most_waiting:
		return "too many"
	if roam != null:
		var no: String = roam.unfit(s)
		if no != "":
			return no
	for all in [s.on, s.back]:
		for id in all:
			var c = all[id]
			if not id is String or not c is Dictionary or not c.get("line") is int or c.line < (0 if roam == null else -1) or c.line >= lines.size() or not c.get("on") is int or absi(c.on) != 1 \
					or not c.get("to") is int or c.to < 0 or c.to >= (lines[c.line].points.size() if c.line >= 0 else 1) or not c.get("herd") is String:
				return "somebody walks nowhere"
			if c.line < 0 and (not c.get("along") is float or not is_finite(c.along) or is_same(all, s.on) and not s.roams.has(c.herd)):
				return "somebody roams with nobody"
			for n in ["off", "pace"] + (["facing", "health", "until"] if is_same(all, s.on) else ["goes"]):
				if not c.get(n) is float or not is_finite(c[n]):
					return "a number is missing"
			if is_same(all, s.on) and (not c.get("at") is Vector2 or not c.at.is_finite() or not c.get("look") is Dictionary or not c.get("far") is bool or not _w.kinds.has(c.get("kind"))):
				return "somebody is nobody"
			if is_same(all, s.back) and not c.get("woke") is bool:
				return "somebody is nobody"
	for o in s.waits:
		if not o is Dictionary or not o.get("id") is String or o.has("at") and not (o.at is Vector2 and o.at.is_finite() and o.get("far") is float and o.get("loud") is float and o.get("by") is String):
			return "somebody waits for nothing"
	return ""
