extends RefCounted
## People who come up a road to a gate that still stands, in groups, on foot and in cars. While it is open they come in, while
## it is shut they stand before it and plead, and in the end go round the long way. Neither is right. Whoever has been bitten
## says that it is nothing, limps, and falls inside. One can see and hear that before.
##   var refugees = lib.of("rules/refugees").new()
##   refugees.setup(w, town)          # after town.setup, if the scene has a part "refugees". Puts itself into w.guests
##   "refugees": {"door", "from": [x, z], "before", "inside", "leave": [x, z] or [], "round", "round_far", "waits": seconds,
##                "since": entry of the course from which their times count (the scene's start without it),
##                "near": [x, z, metres]: only townspeople there want in (all without it),
##                "groups": [{"after": seconds, "many", "car": kind, "bitten": how many of them, "falls": seconds}]}
## They are townspeople (people.gd). Here is only where they want to go. All of it lies in w.s.refugees.

const KIND := "refugees"

var town
var d := {}

var _w


func setup(w, town_) -> void:
	_w = w
	town = town_
	d = w.scene.refugees
	# who: id -> {is: comes | waits | round | in | lost, since, says}
	w.s.refugees = {"group": 0, "who": {}, "in": 0, "round": 0, "lost": 0, "falls": {}}
	w.saved.refugees = w.s.refugees.duplicate(true)      # the world made its first copy before we were there
	w.guests.append(self)


func save() -> Dictionary:
	return {}


func unfit(_from: Dictionary, s: Dictionary) -> String:
	return _w.lib.of("rules/shape").wrong(s.get("refugees"), _w.s.refugees)


func load(_from: Dictionary, _whole: bool) -> void:
	pass


func close() -> void:
	_w.guests.erase(self)
	_w = null
	town = null


func tick(w, _dt: float) -> void:
	if w.turn % 5 != 0:
		return
	var m: Dictionary = w.s.refugees
	var began = w.s.course.get(d.since) if d.has("since") else 0.0
	if began == null:
		return
	while m.group < d.groups.size() and w.s.clock - began >= float(d.groups[m.group].after):
		_come(d.groups[m.group])
		m.group += 1
	# Whoever leaves their car on the road wants in, too
	for p in town.people.all:
		if p.state == "up" and not m.who.has(p.id) and p.id not in d.get("not", []) and (not d.has("near") or p.at.distance_to(_v(d.near)) < d.near[2]):
			m.who[p.id] = {"is": "comes", "since": w.time, "says": 0.0, "to": "", "group": m.group}
	var open: bool = w.s.doors[d.door].open or w.s.doors[d.door].broken
	for id in m.who.keys():
		var now: Dictionary = m.who[id]
		var p = town.people.by_id.get(id)
		if p == null or p.state in ["down", "held"] or p.bitten and not m.falls.has(id):
			if now.is in ["comes", "waits", "round"]:
				now.is = "lost"
				m.lost += 1
			continue
		if p.state != "up":
			continue
		match now.is:
			"comes":
				_send(p, now, d.inside if open or _is_past(p.at) else d.before)
				if p.at.distance_to(_v(d.inside)) < (8.0 if d.has("groups_stand") else 5.0):
					now.is = "in"
					now.since = w.time
					m.in += 1
				elif not open and p.at.distance_to(_v(d.before)) < 5.0:
					now.is = "waits"
					now.since = w.time
			"waits":
				if open:
					now.is = "comes"
				elif w.time - now.since > float(d.waits) or _is_near(p.at):
					now.is = "round"
				else:
					_send(p, now, d.before)
			"round":
				_send(p, now, d.round if now.to != str(d.round_far) and p.at.distance_to(_v(d.round)) > 6.0 else d.round_far)
				if p.at.distance_to(_v(d.round_far)) < 6.0:
					m.round += 1
					now.is = "gone"
					town.people.tell(id, {"day": [{"do": "leave"}], "calm": true})
			"in":
				# They stand about for a while, then somebody shows them on
				if not d.get("leave", []).is_empty() and not m.falls.has(id) and w.time - now.since > 25.0:
					_send(p, now, d.leave)
				if m.falls.has(id) and w.time > m.falls[id] and w.time - now.since > 8.0:
					m.falls.erase(id)
					town.people.tell(id, {"falls": 0.1})
		if w.time > now.says and (now.is in ["comes", "waits"] or now.is == "in" and m.falls.has(id)):
			now.says = w.time + 9.0 + 8.0 * w.rng.randf()
			town.people.says(id, "hides_bite" if m.falls.has(id) else "refugee", m.falls.has(id))


func _come(group: Dictionary) -> void:
	var m: Dictionary = _w.s.refugees
	var fear := float(town.people._d.fear.up[1]) + 6.0
	var bitten := int(group.get("bitten", 0))
	for id in town.people.bring(int(group.many), d.from, "", fear):
		m.who[id] = {"is": "comes", "since": _w.time, "says": _w.time + 6.0 * _w.rng.randf(), "to": "", "group": m.group}
		if bitten > 0:
			bitten -= 1
			m.falls[id] = _w.time + float(group.get("falls", 90))
			town.people.by_id[id].look["limps"] = true
	if group.has("car"):
		town.traffic.bring(group.car, d.road_from, d.road_to)


## Only if it is somewhere else than before, or they have stopped on the way.
func _send(p, now: Dictionary, to: Array) -> void:
	if now.to == str(to) and (p.goes or p.at.distance_to(_v(to)) < 4.0):
		return
	now.to = str(to)
	var off := Vector2(5.0 * _w.rng.randf() - 2.5, 5.0 * _w.rng.randf() - 2.5)
	if to == d.inside and d.has("groups_stand"):
		# those who came together stand together, and the next ones somewhere else
		var spot: Array = d.groups_stand[int(now.get("group", 0)) % d.groups_stand.size()]
		off = Vector2(spot[0] - to[0], spot[1] - to[1]) + off * 0.7
	town.people.tell(p.id, {"walk": [to[0] + off.x, to[1] + off.y]})


## Already through the gate: a gate that is shut behind them doesn't matter any more.
func _is_past(at: Vector2) -> bool:
	return at.distance_to(_v(d.inside)) < _v(d.before).distance_to(_v(d.inside)) - 3.0


func _is_near(at: Vector2) -> bool:
	return _w.s.infected.values().any(func(i): return _w.infected.is_awake(i) and i.at.distance_squared_to(at) < 400.0)


func _v(a: Array) -> Vector2:
	return Vector2(a[0], a[1])


## For the course. `when`: {"refugees": ["in" | "round" | "lost", at least]}
func when(w, k: String, v):
	return w.s.refugees[v[0]] >= int(v[1]) if k == "refugees" else null
