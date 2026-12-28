extends RefCounted
## A place that is held: sides with something in front of them that keeps the infected out for a while, soldiers who have so many
## rounds, boxes that somebody has to carry to them, a horn that calls more, a medic who is bitten and hides it, a car that goes
## through the wire, and soldiers of the other side who come running.
##   var defence = lib.of("rules/defence").new()
##   defence.setup(w, town, crew)     # after both of them, if the scene has a part "defence". Puts itself into w.guests
##   "defence": {"sides": {name: {"at": [x, z], "door": id, "men": [ids], "box": [x, z]}},
##               "boxes": {"at": [x, z], "many": 4, "for_players": 48}, "rounds": 14, "box_rounds": 60,
##               "horn": {"by": infected id, "at": [x, z], "loud": 60, "every": 2.5, "label": "The bus"},
##               "medic": {"who": id, "sits": [x, z], "turns": [x, z], "tells": id of whom one tells, "stands": [x, z], "gate": door}}
##               "crank": {"at": [x, z], "from": what the lamps hang on, "seconds": 10, "gives": 30}: light for a while, once they are out
## Soldiers, refugees and cars belong to the crew, refugees.gd and the town. All of ours lies in w.s.defence, as plain data.

const KIND := "defence"
const POCKET := 16		# rounds for one's own pistol, each time
const ENOUGH := 80		# whoever has so many is offered no more
const REACH := 2.4               # metres, to do something here
const CLOSE := 4.5               # so near nobody waits for an order any more

var town
var crew
var d := {}
var words := {}

var errand
var _w


func setup(w, town_, crew_) -> void:
	_w = w
	errand = w.lib.of("rules/errand")
	town = town_
	crew = crew_
	d = w.scene.defence
	words = w.words.get("defence", {})
	var sides := {}
	for name in d.sides:
		sides[name] = {"box": false, "left": 0}
	var rounds := {}
	for name in d.sides:
		for id in d.sides[name].get("men", []):
			rounds[id] = int(int(d.get("rounds", 14)) * _level("rounds"))
	w.s.defence = {"sides": sides, "boxes": int(d.get("boxes", {}).get("many", 0)), "carries": {}, "doing": {}, "shuts": {}, "rounds": rounds, "hold": false, "shots": 0, "horn": false, "beep": 0.0,
		"medic": {"is": "", "to": "", "told": false, "saw": {}, "gap": 0}, "press": false, "rode": {}, "ram": {}, "runs": {}, "took": {}, "cranked": 0.0, "errands": {}}
	w.saved.defence = w.s.defence.duplicate(true)      # the world made its first copy before we were there
	crew.may_fire = _may_fire
	w.guests.append(self)


func close() -> void:
	crew.may_fire = Callable()
	_w.guests.erase(self)
	_w = null
	town = null
	crew = null


func save() -> Dictionary:
	return {}


func unfit(_from: Dictionary, s: Dictionary) -> String:
	var shape = _w.lib.of("rules/shape")
	var no: String = shape.wrong(s.get("defence"), _w.s.defence)
	if no == "":
		no = shape.each(s.defence.sides, _w.s.defence.sides.values()[0], _w.s.defence.sides.keys())
	return no if no != "" else shape.wrong(s.defence.medic, _w.s.defence.medic)


func load(_from: Dictionary, _whole: bool) -> void:
	pass


func tick(w, dt: float) -> void:
	var m: Dictionary = w.s.defence
	_hands(m)
	_horn(m, dt)
	_come_in_and_shut(m)
	if d.has("medic"):
		_medic(m.medic)
	_ram(m)
	if m.press and w.turn % 40 == 0:
		_press()
	for id in m.runs.keys():
		_run(m, id)
	for h in w.s.heroes.values():
		if errand.due(m.errands, h):
			wish(w, h, {"do": "use", "target": KIND})


# ---------------------------------------------------------------- what players do here

## `levels` in the scene's part: {level: {"rounds": times as many in a box and at the start}}
func _level(what: String) -> float:
	return float(d.get("levels", {}).get(str(_w.s.get("level")), {}).get(what, 1.0))


## What somebody with a box does, and what comes of the work once it is done.
func _hands(m: Dictionary) -> void:
	if m.cranked > 0.0:
		m.cranked -= 0.05
		if m.cranked <= 0.0:
			_w.light.switch(_w, d.crank["from"], false)
	for id in _w.s.heroes:
		var h: Dictionary = _w.s.heroes[id]
		if m.carries.has(id):
			h.tired = true         # nobody runs with a box of rounds
			if h.state != "up":
				m.carries.erase(id)
				m.boxes += 1       # somebody else finds it where the others are. A box is never lost
		var now: Dictionary = h.doing
		if now.get("target", "") == KIND:
			m.doing[id] = {"how": now.how, "left": now.seconds - now.done}
		elif m.doing.has(id):
			var was: Dictionary = m.doing[id]
			m.doing.erase(id)
			if was.left <= 0.11 and h.state == "up":
				_done(m, h, was.how)


func _done(m: Dictionary, h: Dictionary, how: String) -> void:
	var part := how.split(" ")
	match part[0]:
		"box":
			if m.boxes > 0 and not m.carries.has(h.id):
				m.boxes -= 1
				m.carries[h.id] = true
				_pocket(h, POCKET)
		"leave":
			var side: Dictionary = m.sides[part[1]]
			if m.carries.erase(h.id):
				side.box = true
				side.left += int(int(d.boxes.get("for_players", 48)) * _level("rounds"))
				for id in d.sides[part[1]].get("men", []):
					m.rounds[id] += int(int(d.get("box_rounds", 60)) * _level("rounds"))
				_w.noise.make(_w, "door", h.at, 6.0, h.id)
		"rounds":
			var side: Dictionary = m.sides[part[1]]
			var n := mini(POCKET, side.left)
			if n > 0:
				side.left -= n
				_pocket(h, n)
		"crank":
			_w.light.switch(_w, d.crank["from"], true)
			m.cranked = float(d.crank.gives)
		"horn":
			_w.infected.rise(_w, d.horn.by)
		"tell":
			if not m.medic.told:
				m.medic.told = true
				_w.course.do(_w, [{"talk": "tell_marsh", "at": _w.plain(crew.world.at(d.medic.tells)), "hear": 25}], h.id)


## Whoever opens a box fills their own pockets first.
func _pocket(h: Dictionary, n: int) -> void:
	var taken: int = n - _w.things.give(_w, h, "pistol_rounds", n)
	if taken > 0:
		_w.tell(h.id, {"kind": "found", "thing": "pistol_rounds", "count": taken})


## Whoever has a pistol and nothing left to shoot with is told where there is more: at a box that somebody has brought, or
## where the others are. And whoever has a box in the hands, where it is needed.
func own_goals(h: Dictionary) -> Array:
	var m: Dictionary = _w.s.defence
	if not d.has("boxes") or h.state != "up":
		return []
	var out := []
	# once they come, every open side is worth a word
	for name in _to_shut(m):
		# beside it, on our side: whoever stands at the mark mustn't stand in the way
		var door: Dictionary = _w.s.doors[d.sides[name].door]
		out.append({"id": "shut_" + name, "text": words.get("goals", {}).get("shut", ""), "done": false, "at": _w.plain(_shut_mark(name, door))})
	if m.horn and words.get("goals", {}).has("horn"):
		out.append({"id": "horn", "text": words.goals.horn, "done": false, "at": _w.plain(_w.from_plain(d.horn.at))})
	return out + _box_goal(h, m)


## Whoever stands before the gate comes in first and shuts it from there, or they would shut themselves out.
func _shut(w, h: Dictionary, name: String, run: bool) -> String:
	var id: String = d.sides[name].door
	if not _is_before(name, h.at):
		return w.hero.wish(w, h, {"do": "use", "target": id, "how": "close", "run": run})
	h.doing = {}
	h.want = {"kind": "go", "at": _shut_mark(name, w.s.doors[id]), "run": run == true}		# not as a wish, or it would mean the gate again
	w.s.defence.shuts[h.id] = name
	return ""


func _come_in_and_shut(m: Dictionary) -> void:
	for id in m.shuts.keys():
		var h = _w.s.heroes.get(id)
		var name: String = m.shuts[id]
		var door = _w.s.doors.get(d.sides.get(name, {}).get("door", ""))
		if h == null or door == null or not door.open or h.state != "up":
			m.shuts.erase(id)
		elif h.at.distance_to(_shut_mark(name, door)) < 1.0:
			m.shuts.erase(id)
			_w.hero.wish(_w, h, {"do": "use", "target": d.sides[name].door, "how": "close"})
		elif h.want.get("kind", "") != "go":
			m.shuts.erase(id)


## On the side from which they come?
func _is_before(name: String, at: Vector2) -> bool:
	var door: Dictionary = _w.s.doors[d.sides[name].door]
	var along: Vector2 = door.to - door.from
	return along.cross(at - door.from) * along.cross(_w.from_plain(d.sides[name].box) - door.from) < 0.0


## A heavy gate opens by itself only for whoever comes home (asked by things.gd).
func opens_for(h: Dictionary, id: String) -> bool:
	return d.sides.keys().any(func(name): return d.sides[name].get("door", "") == id and _is_before(name, h.at))


func _shut_mark(name: String, door: Dictionary) -> Vector2:
	return door.at.move_toward(_w.from_plain(d.sides[name].box), 2.2)


## The sides whose gate stands open although they are coming.
func _to_shut(m: Dictionary) -> Array:
	if not m.press or m.medic.is == "goes" or _w.s.flags.has("east"):
		return []
	return d.sides.keys().filter(func(name):
		var door = _w.s.doors.get(d.sides[name].get("door", ""))
		return door != null and door.open and not door.broken and door.kind == "gate")


func _box_goal(h: Dictionary, m: Dictionary) -> Array:
	var to = null
	var least := INF
	var carries: bool = m.carries.has(h.id)
	if not carries and (not _is_out(h) or m.boxes == 0 and m.sides.values().all(func(s): return s.left <= 0)):
		return []
	for name in d.sides:
		if d.sides[name].has("box") and (not m.sides[name].box if carries else m.sides[name].left > 0):
			var far: float = h.at.distance_to(_w.from_plain(d.sides[name].box))
			if far < least:
				least = far
				to = d.sides[name].box
	if not carries and to == null:
		to = d.boxes.at
	if to == null:
		return []
	return [{"id": "box" if carries else "rounds", "text": words.get("goals", {}).get("box" if carries else "rounds", ""), "done": false, "at": [float(to[0]), float(to[1])]}]


func _is_out(h: Dictionary) -> bool:
	var guns := [h.weapon, h.other].filter(func(g): return str(g.get("id", "")).begins_with("pistol"))
	return not guns.is_empty() and guns.all(func(g): return int(g.get("rounds", 0)) == 0) and _w.things.has(h, "pistol_rounds") == 0


func _offers(h: Dictionary) -> Array:
	var m: Dictionary = _w.s.defence
	var out := []
	if d.has("boxes"):
		if m.boxes > 0 and not m.carries.has(h.id) and _near(h, d.boxes.at):
			out.append(_verb("box", 1.0))
	for name in d.sides:
		if d.sides[name].has("box") and _near(h, d.sides[name].box):
			if m.carries.has(h.id):
				out.append(_verb("leave " + name, 1.0))
			elif m.sides[name].left > 0 and _w.things.has(h, "pistol_rounds") < ENOUGH:
				out.append(_verb("rounds " + name, 1.5))
	if d.has("crank") and _w.s.dark.has(d.crank["from"]) and _near(h, d.crank.at):
		out.append(_verb("crank", float(d.crank.seconds)))
	if m.horn and _near(h, d.horn.at):
		out.append(_verb("horn", 4.0))
	if d.has("medic") and m.medic.saw.has(h.id) and not m.medic.told and m.medic.is == "back" and crew.world.is_up(d.medic.tells) and h.at.distance_to(crew.world.at(d.medic.tells)) < REACH + 0.6:
		out.append(_verb("tell", 1.0))
	return out


func _near(h: Dictionary, at) -> bool:
	return h.at.distance_to(_w.from_plain(at)) < REACH


func _verb(how: String, seconds: float) -> Dictionary:
	return {"how": how, "label": words.get("do", {}).get(how.get_slice(" ", 0), how), "seconds": seconds, "loud": 0.0, "can": true, "why": ""}


func at_hand(_w2, h: Dictionary):
	if h.state != "up":
		return null
	var all := _offers(h)
	return null if all.is_empty() else {"target": KIND, "label": words.get("at", {}).get(all[0].how.get_slice(" ", 0), ""), "verbs": all}


## What a right click can mean here.
func _things(h: Dictionary) -> Array:
	var m: Dictionary = _w.s.defence
	var out := []
	if d.has("boxes") and m.boxes > 0 and not m.carries.has(h.id):
		out.append([_w.from_plain(d.boxes.at), 3.0])		# the pile lies beside where one stands
	for name in d.sides:
		if d.sides[name].has("box") and (m.carries.has(h.id) or m.sides[name].left > 0 and _w.things.has(h, "pistol_rounds") < POCKET):
			out.append(_w.from_plain(d.sides[name].box))
	if d.has("crank") and _w.s.dark.has(d.crank["from"]):
		out.append(_w.from_plain(d.crank.at))
	if m.horn:
		out.append(_w.from_plain(d.horn.at))
	if d.has("medic") and m.medic.saw.has(h.id) and not m.medic.told and m.medic.is == "back" and crew.world.is_up(d.medic.tells):
		out.append(crew.world.at(d.medic.tells))
	return out


func wish(w, h: Dictionary, what: Dictionary):
	if what.get("do", "") in ["go", "hold", "attack", "use"]:
		w.s.defence.shuts.erase(h.id)
	if what.get("do", "") == "go" and h.state == "up" and h.get("car", "") == "":
		# a gate of wire is thin: a click near one that has to be shut means it, and so does one on its mark
		for name in _to_shut(w.s.defence):
			var door: Dictionary = w.s.doors[d.sides[name].door]
			var at = what.get("at")		# the window sends [x, z]
			var to: Vector2 = at if at is Vector2 else Vector2(at[0], at[1]) if at is Array and at.size() == 2 else Vector2.INF
			if h.doors.has(d.sides[name].door) and to.is_finite() and h.at.distance_to(door.at) < 60.0 \
					and (to.distance_to(Geometry2D.get_closest_point_to_segment(to, door.from, door.to)) < 1.6 or to.distance_to(_shut_mark(name, door)) < 1.2):
				return _shut(w, h, name, what.get("run", false))
	if what.get("do", "") == "use" and what.get("how", "") in ["", "close"] and h.state == "up" and h.doing.is_empty():
		for name in _to_shut(w.s.defence):
			if what.get("target", "") == d.sides[name].door and _is_before(name, h.at):
				return _shut(w, h, name, what.get("run", false))
	if what.get("do", "") == "use" and what.get("how", "") in ["", "open"] and w.s.defence.press and not w.s.flags.has("east"):
		# a click from afar on the sign of a shut gate goes there. Only whoever stands at it opens it, while they come
		for name in d.sides:
			var door = w.s.doors.get(d.sides[name].get("door", ""))
			if door != null and what.get("target", "") == d.sides[name].door and not door.open and h.at.distance_to(door.at) > 7.0:
				return w.hero.wish(w, h, {"do": "go", "at": d.sides[name].box, "run": what.get("run", false)})
	errand.note(w.s.defence.errands, h, what, _things(h) if what.get("do", "") == "go" else [])
	if what.get("do", "") != "use" or what.get("target", "") != KIND:
		return null
	if h.state != "up":
		return "Not now"
	for v in _offers(h):
		if v.how == what.get("how", "") or what.get("how", "") == "":
			h.want = {}
			w.body.stop(h.id)
			w.things._do(w, h, v.how, v.label, v.seconds, KIND, h.at)
			return ""
	return "Not here"


## `post`: how many boxes are left, and for each side the rounds that lie there, -1 where nobody has brought any.
func me(w, h: Dictionary) -> Dictionary:
	var m: Dictionary = w.s.defence
	var out := {"post": {"boxes": m.boxes, "sides": {}}}
	if m.horn:
		out.post.horn = true
	# who comes running out of the dark isn't always one of them
	if _w.s.has("refugees"):
		var friends := {}
		for id in d.get("runs", []):		# the Russians, once they come
			if crew.world.men.has(id) and _w.s.flags.has("east") and not _w.s.flags.has("held"):
				friends[id] = crew.world.at(id)
		for id in friends:
			if _w.sight.is_in_sight(w, h, friends[id]) and out.post.get("run", []).size() < 6 and not out.post.get("run", []).any(func(o): return _w.from_plain(o).distance_to(friends[id]) < 5.0):
				out.post.get_or_add("run", []).append(_w.plain(friends[id]))
		for id in _w.s.refugees.who:
			var p = town.people.by_id.get(id) if _w.s.refugees.who[id].is in ["comes", "waits", "round"] else null
			if p != null and _w.sight.is_in_sight(w, h, p.at) and not out.post.get("flee", []).any(func(o): return _w.from_plain(o).distance_to(p.at) < 5.0):
				out.post.get_or_add("flee", []).append(_w.plain(p.at))
	for name in m.sides:
		out.post.sides[name] = m.sides[name].left if m.sides[name].box else -1
	if m.carries.has(h.id):
		out.hands = "rounds"
	return out


func carried(hero: String) -> String:
	return "rounds" if _w.s.defence.carries.has(hero) else ""


# ---------------------------------------------------------------- the soldiers

## Whether this soldier shoots at this infected now. While fire is held, only once a player has shot or it is nearly there.
func _may_fire(id: String, foe: String) -> bool:
	var m: Dictionary = _w.s.defence
	if m.hold:
		if _w.count.shots == m.shots and not _is_close(foe):
			return false
		m.hold = false
	# nobody shoots past one of us from behind: whoever is at a player's throat is the player's own
	var there: Vector2 = _w.s.infected[foe].at
	if not crew.world.at(id).distance_to(there) < 6.0 and _w.s.heroes.values().any(func(h): return h.state in ["up", "grabbed"] and h.at.distance_to(there) < 4.0):
		return false
	if not m.rounds.has(id):
		return true
	if m.rounds[id] <= 0:
		return false
	m.rounds[id] -= 1
	return true


func _is_close(foe: String) -> bool:
	var at: Vector2 = _w.s.infected[foe].at
	for name in d.sides:
		if at.distance_to(_w.from_plain(d.sides[name].at)) < CLOSE:
			return true
	return false


## Those who come running stand and turn round once they are there. Whoever comes for them on the way is shot at all the same.
func _run(m: Dictionary, id: String) -> void:
	var run: Dictionary = m.runs[id]
	if not crew.world.is_up(id):
		m.runs.erase(id)
		return
	var to: Vector2 = _w.from_plain(run.to)
	if crew.world.at(id).distance_to(to) < 1.6:
		m.runs.erase(id)
		crew.world.stop(id)
		_w.body.turn(id, float(run.get("look", 0.0)), 5.0)
	elif not _w.s.crew.holds.has(id) and _w.turn % 5 == 0:
		crew.world.walk(id, to, float(run.get("speed", 3.6)))


## Whoever has lost the way goes on to one of the sides, and once nobody else is to come, to where players are. So nobody has to look for the last one.
func _press() -> void:
	var up: Array = _w.on_their_feet()
	for i in _w.s.infected.values():
		if i.state == "idle" or i.state == "linger" and i.left < 3.0:
			var side: Dictionary = d.sides.values()[_w.rng.randi() % d.sides.size()]
			if i.state == "idle":
				_w.infected.wake(_w, i)
			i.state = "come"
			i.tried = 0.0
			i.place = _w.from_plain(side.at) if up.is_empty() or not _w.s.crew.sending.is_empty() else up[_w.rng.randi() % up.size()].at


# ---------------------------------------------------------------- the horn

## It sounds as long as somebody lies on the wheel.
func _horn(m: Dictionary, dt: float) -> void:
	if not m.horn:
		return
	var i = _w.s.infected.get(d.horn.by)
	if i == null or i.state != "lying":
		m.horn = false
		return
	m.beep -= dt
	if m.beep <= 0.0:
		m.beep = float(d.horn.get("every", 2.5))
		# only people hear it here: whom it calls from the land is in the scene's course. They would only stand round the bus
		_w.noise.only_players(_w, "horn", i.at, float(d.horn.loud), i.id)


# ---------------------------------------------------------------- the medic who wants to help

## "" stands around, goes: to one of them, back: bitten, on the way back or there, sits: was sent away from the others, turned
func _medic(m: Dictionary) -> void:
	var id: String = d.medic.who
	var world = crew.world
	if m.is == "turned" or not world.men.has(id):
		return
	if not world.is_up(id):
		return
	var at: Vector2 = world.at(id)
	if m.is in ["goes", "back"]:
		_slip_through(m, id, at)
		if _w.s.crew.holds.has(id):
			# he gets away once more, whoever it is. The crew lets go of whoever was hit
			var by = _w.s.infected.get(_w.s.crew.holds[id].by)
			if by != null:
				_w.infected.hurt(_w, by, 8.0, at, id, 0.0, 1.0)
	match m.is:
		"goes":
			var i = _w.s.infected.get(m.to)
			if i == null or i.state == "dead":
				m.is = ""          # somebody was quicker
				world.walk(id, _w.from_plain(d.medic.stands), 1.8)
				return
			var reach: Vector2 = _w.body.nearest(at, i.at)
			if at.distance_to(i.at) < 1.5:
				m.is = "back"
				_w.s.crew.holds.erase(id)
				_w.infected.hurt(_w, i, 45.0, at, id, 1.6, 0.8)
				_w.noise.make(_w, "shot", at, 60.0, id)
				_w.tell_who_sees(at, {"kind": "hit", "who": id, "at": _w.plain(at), "by": m.to})
				_w.course.do(_w, [{"talk": "doyle_back", "at": _w.plain(at), "hear": 30}], "")
				world.walk(id, _w.from_plain(d.medic.stands), 2.4)
			elif at.distance_to(reach) > 0.7 and _w.turn % 5 == 0:
				world.walk(id, reach, 2.2)
		"back":
			var to: Vector2 = _w.from_plain(d.medic.sits if m.told else d.medic.stands)
			if at.distance_to(to) > 1.2:
				if _w.turn % 10 == 0 and not _w.s.crew.holds.has(id):
					world.walk(id, to, 1.6)
			else:
				world.stop(id)
				_w.act(id, "sit" if m.told else "hides_hand")
			for h in _w.s.heroes.values():
				if h.seen.has(id) and h.at.distance_to(at) < 14.0:
					m.saw[h.id] = true


## He knows the gap beside the frames, so a shut gate doesn't keep him out or in. Two seconds, and only at the wire itself.
func _slip_through(m: Dictionary, id: String, at: Vector2) -> void:
	var gate: Dictionary = _w.s.doors[d.medic.gate]
	var wire := Geometry2D.get_closest_point_to_segment(at, gate.from, gate.to)
	var to: Vector2 = _w.from_plain(d.medic.stands)
	if m.is == "goes" and _w.s.infected.has(m.to):
		to = _w.s.infected[m.to].at
	if gate.open or at.distance_to(wire) > 1.6 or Geometry2D.segment_intersects_segment(at, to, gate.from, gate.to) == null:
		m.gap = 0
		return
	m.gap += 1
	if m.gap >= 40:
		m.gap = 0
		_w.body.seat(id, "", wire + (wire - at).normalized() * 0.9)


## He gets up as one of them. Where, depends on whether anybody has told.
func _turns() -> void:
	var m: Dictionary = _w.s.defence.medic
	var id: String = d.medic.who
	if m.is != "back" or not crew.world.is_up(id):
		return
	m.is = "turned"
	var at: Vector2 = crew.world.at(id) if m.told else _w.from_plain(d.medic.turns)
	var look: Dictionary = crew.world.men[id].look.duplicate()
	look.name = crew.world.men[id].name
	_w.body.take(id)
	_w.s.crew.men.erase(id)
	_w.infected.add(_w, {"id": id + "_dead", "kind": "stander", "at": crew.world.nearest_free(at), "facing": 0.0, "look": look, "lying": true})
	_w.infected.rise(_w, id + "_dead")
	_w.s.infected[id + "_dead"].left = 2.0
	if not m.told:
		_w.noise.make(_w, "break", at, 25.0, id + "_dead")
		_w.course.do(_w, [{"talk": "inside", "at": _w.plain(at), "hear": 60}, {"flag": "set_broken"}], "")


# ---------------------------------------------------------------- a car that doesn't stop

func _ram(m: Dictionary) -> void:
	if m.ram.is_empty():
		return
	var c = town.traffic.cars.get(m.ram.car)
	if c == null:
		m.ram = {}
		return
	var door = _w.s.doors.get(m.ram.breaks)
	if door != null and not door.broken and c.at.distance_to(door.at) < c.half + 1.5:
		_w.doors.fall(_w, m.ram.breaks)
		town.traffic.hit(c.id, 40.0)
	for part in [_w.s.infected.values(), _w.s.heroes.values()]:
		for o in part:
			if o.state != "dead" and absf(c.speed) > 3.0 and o.at.distance_to(c.at + c.nose * c.half) < 1.5 and not m.ram.hit.has(o.id):
				m.ram.hit[o.id] = true
				if _w.s.heroes.has(o.id):
					_w.hero.hurt(_w, o, 35.0, c.id)
				else:
					_w.infected.hurt(_w, o, 120.0, c.at, c.id, 2.0, 2.0)
	if not _w.body.is_going(c.id) and c.at.distance_to(_w.from_plain(m.ram.to)) < 4.0:
		town.traffic.stands(c.id)
		m.rode[c.id] = true
		m.ram = {}


# ---------------------------------------------------------------- the scene's course

## `do`: {"horn": true}, {"medic": "goes", "to": infected id} or {"medic": "turns"}, {"hold_fire": true}, {"keep": true}: everybody down begins here again,
## {"press": true}: those who lose the way go on to a side, {"come": [{"id", "at", "look", "to", "lying"}]}, {"rides": kind, "id", "from", "to", "speed", "breaks": door},
## {"run": {id: {"at", "side", "look", "to"}}, "speed"}, {"swing": door, "open": true}, {"gives": [[thing, count]]} to everybody, with "lacking": true only what somebody hasn't got
func do(w, e: Dictionary, _who: String) -> bool:
	var m: Dictionary = w.s.defence
	if e.has("horn"):
		m.horn = e.horn
	elif e.has("medic"):
		if e.medic == "turns":
			_turns()
		elif m.medic.is == "" and crew.world.is_up(d.medic.who):
			m.medic.is = "goes"
			m.medic.to = e.to
	elif e.has("hold_fire"):
		m.hold = e.hold_fire
		m.shots = w.count.shots
	elif e.has("press"):
		m.press = e.press
	elif e.has("keep"):
		w.safe.keep(w, "")
	elif e.has("come"):
		for one in e.come:
			w.infected.add(w, {"id": one.id, "kind": one.get("kind", "stander"), "at": one.at, "facing": float(one.get("facing", 0.0)), "look": one.get("look", {}), "lying": one.get("lying", false)})
			if one.has("to"):
				w.infected.wake(w, w.s.infected[one.id])
				var up: Array = w.on_their_feet()		# "player": whoever is nearest just then
				up.sort_custom(func(a, b): return a.at.distance_squared_to(w.from_plain(one.at)) < b.at.distance_squared_to(w.from_plain(one.at)))
				w.s.infected[one.id].place = w.from_plain(one.to) if one.to is Array else up[0].at if not up.is_empty() else w.s.infected[one.id].at
	elif e.has("rides"):
		town.traffic.ride(e.id, e.rides, w.from_plain(e.from), w.from_plain(e.to), float(e.speed))
		m.ram = {"car": e.id, "to": e.to, "breaks": e.get("breaks", ""), "hit": {}}
	elif e.has("run"):
		for id in e.run:
			var one: Dictionary = e.run[id]
			if not crew.world.men.has(id):
				crew.world.put(id, {"at": one.at, "side": one.side, "look": one.look, "name": one.get("name", "")})
			m.runs[id] = {"to": one.to, "speed": float(e.get("speed", 3.6)), "look": float(one.get("look_to", 0.0))}
	elif e.has("swing"):
		if not w.s.doors[e.swing].broken and w.s.doors[e.swing].open != e.open:
			w.doors.swing(w, e.swing, e.open, "")
	elif e.has("gives"):
		for h in w.s.heroes.values():
			var without: bool = not e.get("lacking", false) or e.gives.all(func(g): return w.things.has(h, g[0]) == 0)
			for g in e.gives if without else []:
				w.things.give(w, h, g[0], int(g[1]))
	else:
		return false
	return true


## `when`: "left": at most so many infected are on their feet and nobody is still to come, "fallen": [ids], "near": [infected id, [x, z], metres],
## "sounds": whether the horn does, "side": [name, "open"], "rode": the car that has come to a stop, "boxes_out": true once each box lies at a side or was used up on the way
func when(w, k: String, v):
	match k:
		"left":
			return w.s.crew.sending.is_empty() and w.s.infected.values().filter(func(i): return i.state != "dead" and i.state != "lying").size() <= int(v)
		"fallen":
			return v.all(func(id): return w.s.infected.has(id) and w.s.infected[id].state == "dead")
		"near":
			var i = w.s.infected.get(v[0])
			return i != null and i.state != "dead" and i.at.distance_to(w.from_plain(v[1])) < float(v[2])
		"sounds":
			return w.s.defence.horn == v
		"boxes_out":
			return (w.s.defence.boxes == 0 and w.s.defence.carries.is_empty()) == v
		"rode":
			return w.s.defence.rode.has(v)
		"side":
			var door: Dictionary = w.s.doors[d.sides[v[0]].door]
			return door.open or door.broken
	return null
